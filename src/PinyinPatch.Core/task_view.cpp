#include "task_view.h"
#include "compatibility.h"
#include "flow.h"

#include <dwmapi.h>
#include <imm.h>
#include <shellapi.h>

namespace pp {
namespace {
// A failed DWM query proves neither that Task View is open nor that it closed.
bool visibilityConfirmed(HWND window, bool expected) {
    if (!IsWindowVisible(window)) return !expected;
    DWORD cloaked = 0;
    return SUCCEEDED(DwmGetWindowAttribute(window, DWMWA_CLOAKED, &cloaked, sizeof(cloaked))) &&
           (cloaked == 0) == expected;
}

ComPtr<IUIAutomationCondition> idCondition(IUIAutomation* automation, const wchar_t* name) {
    VARIANT id{};
    id.vt = VT_BSTR;
    id.bstrVal = SysAllocString(name);
    ComPtr<IUIAutomationCondition> condition;
    if (id.bstrVal) automation->CreatePropertyCondition(UIA_AutomationIdPropertyId, id, &condition);
    VariantClear(&id);
    return condition;
}

bool hasId(IUIAutomationElement* element, const wchar_t* id) {
    BSTR value = nullptr;
    const bool match = element && SUCCEEDED(element->get_CurrentAutomationId(&value)) && value &&
                       wcscmp(value, id) == 0;
    SysFreeString(value);
    return match;
}

bool hasType(IUIAutomationElement* element, CONTROLTYPEID expected) {
    CONTROLTYPEID type{};
    return element && SUCCEEDED(element->get_CurrentControlType(&type)) && type == expected;
}

std::wstring nameOf(IUIAutomationElement* element) {
    BSTR value = nullptr;
    if (!element || FAILED(element->get_CurrentName(&value)) || !value) return {};
    std::unique_ptr<wchar_t, decltype(&SysFreeString)> text(value, SysFreeString);
    return {value, SysStringLen(value)};
}

} // namespace

bool TaskView::prepare() {
    if (FAILED(CoCreateInstance(CLSID_CUIAutomation8, nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&automation_))) ||
        // A scheduled process cannot rely on UIA's implicit foreground transfer. Focus only
        // the verified desktop item ourselves, after Explorer has opened Task View.
        FAILED(automation_->put_AutoSetFocus(FALSE)) ||
        FAILED(automation_->put_ConnectionTimeout(250)) ||
        FAILED(automation_->put_TransactionTimeout(250))) return false;
    listCondition_ = idCondition(automation_.Get(), compat::desktopList);
    if (!listCondition_) return false;

    // Prefer Explorer's own taskbar action. Resolving it before filtering shortens the pause.
    taskbar_ = FindWindowW(compat::taskbarClass, nullptr);
    const auto condition = idCondition(automation_.Get(), compat::taskViewButton);
    Element bar, button;
    BOOL enabled = FALSE;
    if (condition && windowProcess(taskbar_) == env_.shell.pid &&
        SUCCEEDED(automation_->ElementFromHandle(taskbar_, &bar)) && trusted(bar.Get()) &&
        SUCCEEDED(bar->FindFirst(TreeScope_Descendants, condition.Get(), &button)) && trusted(button.Get()) &&
        SUCCEEDED(button->get_CurrentIsEnabled(&enabled)) && enabled &&
        SUCCEEDED(button->GetCurrentPatternAs(UIA_TogglePatternId, IID_PPV_ARGS(&toggle_))) && toggle_) {
        button_ = button;
    }
    return true;
}

bool TaskView::contextValid() const {
    if (!guard_.active() || !interactiveDesktop() || !env_.shell.valid()) return false;
    if (!view_) return guard_.active();
    return view_ == GetForegroundWindow() && windowProcess(view_) == env_.shell.pid &&
           GetWindowThreadProcessId(view_, nullptr) == thread_ &&
           classIs(view_, compat::taskViewClass) && visibilityConfirmed(view_, true) && guard_.active();
}

HWND TaskView::focusWindow() const {
    GUITHREADINFO info{sizeof(info)};
    if (!view_ || !contextValid() || !GetGUIThreadInfo(thread_, &info) ||
        info.hwndActive != view_ || !info.hwndFocus || GetAncestor(info.hwndFocus, GA_ROOT) != view_ ||
        !classIs(info.hwndFocus, compat::inputSiteClass) || windowProcess(info.hwndFocus) != env_.shell.pid ||
        GetWindowThreadProcessId(info.hwndFocus, nullptr) != thread_) return nullptr;
    return info.hwndFocus;
}

bool TaskView::postKey(UINT key, HWND target) {
    if (!target || focusWindow() != target || !guard_.active()) return false;
    const LPARAM bits = 1 | (MapVirtualKeyW(key, MAPVK_VK_TO_VSC) << 16);
    if (!PostMessageW(target, WM_KEYDOWN, key, bits)) return false;
    // F2 may enter edit mode even if posting the matching key-up fails.
    if (key == VK_F2) requested_ = true;
    return PostMessageW(target, WM_KEYUP, key, bits | 0xc0000000) != FALSE;
}

bool TaskView::trusted(IUIAutomationElement* element) const {
    int id = 0;
    return element && SUCCEEDED(element->get_CurrentProcessId(&id)) &&
           static_cast<DWORD>(id) == env_.shell.pid;
}

bool TaskView::same(IUIAutomationElement* a, IUIAutomationElement* b) const {
    BOOL match = FALSE;
    return a && b && SUCCEEDED(automation_->CompareElements(a, b, &match)) && match;
}

Element TaskView::focus() const {
    Element focused;
    if (FAILED(automation_->GetFocusedElement(&focused)) || !trusted(focused.Get())) return {};
    return focused;
}

Element TaskView::selected() const {
    ComPtr<IUIAutomationSelectionPattern> pattern;
    ComPtr<IUIAutomationElementArray> items;
    int size = 0;
    Element item;
    if (!list_ || FAILED(list_->GetCurrentPatternAs(UIA_SelectionPatternId, IID_PPV_ARGS(&pattern))) ||
        !pattern || FAILED(pattern->GetCurrentSelection(&items)) || !items ||
        FAILED(items->get_Length(&size)) || size != 1 || FAILED(items->GetElement(0, &item)) ||
        !trusted(item.Get()) || !hasType(item.Get(), UIA_ListItemControlTypeId)) return {};
    return item;
}

bool TaskView::itemFocused() const {
    return same(item_.Get(), focus().Get()) && same(item_.Get(), selected().Get());
}

bool TaskView::editorFocused() const {
    const Element editor = focus();
    if (!hasId(editor.Get(), compat::renameBox) || !hasType(editor.Get(), UIA_EditControlTypeId))
        return false;
    ComPtr<IUIAutomationTreeWalker> walker;
    if (FAILED(automation_->get_RawViewWalker(&walker)) || !walker) return false;
    Element current = editor;
    for (int depth = 0; depth < 8; ++depth) {
        Element parent;
        if (FAILED(walker->GetParentElement(current.Get(), &parent)) || !trusted(parent.Get())) return false;
        if (same(item_.Get(), parent.Get())) return true;
        current = parent;
    }
    return false;
}

Code TaskView::open() {
    if (!contextValid()) return Code::contextChanged;
    const auto previous = GetForegroundWindow();
    if (env_.shell.viewInForeground()) return Code::taskViewActive;

    if (button_) {
        ToggleState state{};
        if (!trusted(button_.Get()) || !hasId(button_.Get(), compat::taskViewButton) ||
            FAILED(toggle_->get_CurrentToggleState(&state))) return Code::contextChanged;
        if (state != ToggleState_Off) return Code::taskViewActive;
        if (taskbar_ != FindWindowW(compat::taskbarClass, nullptr) || !contextValid() ||
            env_.shell.viewInForeground()) return Code::contextChanged;
        if (FAILED(toggle_->Toggle())) return Code::openFailed;
    } else {
        // No taskbar control (e.g. hidden by the user). Never issue two toggle requests:
        // a late first request could otherwise close the very view we need to validate.
        SHELLEXECUTEINFOW request{sizeof(request)};
        request.fMask = SEE_MASK_FLAG_NO_UI | SEE_MASK_NOASYNC;
        request.lpFile = compat::taskViewUri;
        request.nShow = SW_SHOWNORMAL;
        if (!contextValid() || env_.shell.viewInForeground()) return Code::contextChanged;
        if (!ShellExecuteExW(&request)) return Code::openFailed;
    }

    const bool opened = until(850ms, [&] {
        const auto candidate = GetForegroundWindow();
        if (!candidate || candidate == previous || windowProcess(candidate) != env_.shell.pid) return false;
        if (!classIs(candidate, compat::taskViewClass) || !visibilityConfirmed(candidate, true)) return false;
        Element root, list;
        if (FAILED(automation_->ElementFromHandle(candidate, &root)) || !trusted(root.Get()) ||
            FAILED(root->FindFirst(TreeScope_Descendants, listCondition_.Get(), &list)) ||
            !trusted(list.Get()) || !hasType(list.Get(), UIA_ListControlTypeId)) return false;
        view_ = candidate;
        thread_ = GetWindowThreadProcessId(candidate, nullptr);
        list_ = list;
        return true;
    });
    return opened ? Code::ok : Code::openFailed;
}

Code TaskView::select() {
    if (!until(250ms, [&] {
        item_ = selected();
        original_ = nameOf(item_.Get());
        return !original_.empty();
    })) return Code::selectionMissing;
    if (!same(item_.Get(), selected().Get()) || !contextValid() || FAILED(item_->SetFocus()))
        return Code::focusFailed;
    return until(250ms, [&] { return focusWindow() && itemFocused(); }) ? Code::ok : Code::focusFailed;
}

Code TaskView::beginRename() {
    const auto target = focusWindow();
    if (!target || !itemFocused() || !postKey(VK_F2, target)) return Code::focusFailed;
    const auto ok = until(300ms, [&] { return editorFocused() && focusWindow(); });
    return ok ? Code::ok : Code::renameFailed;
}

Code TaskView::toggle(Result& result) {
    const HWND target = focusWindow();
    if (!target || !editorFocused()) return Code::contextChanged;
    if (!env_.pinyin(thread_)) return Code::pinyinUnavailable;
    HWND ime = nullptr;
    const auto send = [&](WPARAM command, LPARAM value, DWORD_PTR& reply) {
        if (!ime || !classIs(ime, compat::imeClass) || windowProcess(ime) != env_.shell.pid ||
            GetWindowThreadProcessId(ime, nullptr) != thread_ ||
            ImmGetDefaultIMEWnd(target) != ime || target != focusWindow() || !guard_.active()) return false;
        return SendMessageTimeoutW(ime, WM_IME_CONTROL, command, value,
            SMTO_ABORTIFHUNG | SMTO_BLOCK | SMTO_ERRORONEXIT, 100, &reply) != 0;
    };
    DWORD_PTR reply{};
    bool responded = false;
    if (!until(200ms, [&] {
        ime = ImmGetDefaultIMEWnd(target);
        responded = send(compat::getOpen, 0, reply);
        return responded && reply == 1;
    })) return responded ? Code::imeClosed : Code::imeUnavailable;
    if (!send(compat::getConversion, 0, reply)) return Code::imeUnavailable;
    result.before = static_cast<int>(reply);
    const auto next = oppositeMode(result.before);
    if (!next || reply > INT_MAX) return Code::unsupportedMode;
    if (!env_.pinyin(thread_) || !editorFocused() || !send(compat::getOpen, 0, reply) || reply != 1 ||
        !send(compat::getConversion, 0, reply) || reply != static_cast<DWORD_PTR>(result.before))
        return Code::contextChanged;
    if (!editorFocused()) return Code::contextChanged;
    if (!send(compat::setConversion, *next, reply) || reply != 0) return Code::writeFailed;
    if (!until(150ms, [&] {
        if (!send(compat::getConversion, 0, reply)) return false;
        result.after = static_cast<int>(reply);
        return reply == static_cast<DWORD_PTR>(*next);
    })) return Code::verificationFailed;
    return editorFocused() ? Code::ok : Code::contextChanged;
}

Code TaskView::cancel() {
    const HWND target = focusWindow();
    if (!target) return Code::contextChanged;
    if (editorFocused()) {
        if (!postKey(VK_ESCAPE, target)) return Code::cancelFailed;
    } else if (!itemFocused()) return Code::cancelFailed;
    if (!until(300ms, [&] { return itemFocused(); })) return Code::cancelFailed;
    const auto name = nameOf(item_.Get());
    if (name.empty()) return Code::cancelFailed;
    return name == original_ ? Code::ok : Code::nameChanged;
}

bool TaskView::close() {
    const HWND target = focusWindow();
    if (!target || !trusted(list_.Get()) || (requested_ && !itemFocused()) ||
        !postKey(VK_ESCAPE, target)) return false;
    // Explorer can keep the window visible through the end of its closing animation.
    const auto deadline = Clock::now() + 750ms;
    while (guard_.active() && Clock::now() < deadline) {
        if (!interactiveDesktop() || !env_.shell.valid()) return false;
        if (GetForegroundWindow() != view_ && visibilityConfirmed(view_, false)) return true;
        Sleep(5);
    }
    return false;
}
} // namespace pp
