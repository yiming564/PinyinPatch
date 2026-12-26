#include "flow.h"

#include <cstdlib>
#include <vector>

using namespace pp;

int windowSwitchTest();
int editorPeer(DWORD parent);

namespace {
struct FakeTarget {
    Code failure = Code::ok;
    std::string steps;
    bool owned = false;
    bool requested = false;
    bool badReadback = false;

    Code open() {
        steps += "open ";
        owned = failure != Code::openFailed;
        return owned ? Code::ok : failure;
    }

    Code select() {
        steps += "select ";
        return failure == Code::selectionMissing ? failure : Code::ok;
    }

    Code beginRename() {
        steps += "rename ";
        requested = failure != Code::focusFailed;
        return requested && failure != Code::renameFailed ? Code::ok : failure;
    }

    Code toggle(Result& result) {
        steps += "toggle ";
        result.before = 0;
        result.after = badReadback ? 0 : compat::chinese;
        return failure == Code::writeFailed || failure == Code::unsupportedMode ? failure : Code::ok;
    }

    Code cancel() {
        steps += "cancel ";
        return failure == Code::nameChanged || failure == Code::cancelFailed ? failure : Code::ok;
    }

    bool close() {
        steps += "close";
        return failure != Code::closeFailed;
    }

    bool ownsView() const { return owned; }
    bool renameRequested() const { return requested; }
};

void require(bool value, const char* label) {
    if (!value) {
        fprintf(stderr, "FAILED: %s\n", label);
        std::exit(EXIT_FAILURE);
    }
}
struct FakeDesktop {
    std::vector<Code> states;
    size_t index = 0;
    Clock::time_point time{};

    Code readiness() {
        require(index < states.size(), "no extra probes");
        return states[index++];
    }

    Clock::time_point now() const { return time; }
    void wait(DWORD ms) { time += std::chrono::milliseconds(ms); }
};

void testReadiness() {
    FakeDesktop available{{Code::ok}};
    auto budget = startupBudget(Source::logon);
    require(awaitReady(available, available, budget) == Code::ok &&
            available.now() == Clock::time_point{}, "no delay on a ready desktop");

    FakeDesktop session;
    session.states.push_back(Code::shellUnavailable);
    session.states.insert(session.states.end(), 43200, Code::desktopUnavailable);
    session.states.insert(session.states.end(), 7000, Code::controlsHeld);
    session.states.push_back(Code::pinyinUnavailable);
    session.states.push_back(Code::taskViewActive);
    session.states.push_back(Code::ok);
    require(awaitReady(session, session, budget) == Code::ok, "resume after unlock and release");
    require(session.now().time_since_epoch() == 6h + 70s + 150ms && budget == 60s - 150ms,
            "exclude all locked and held time from startup budget");

    FakeDesktop manual;
    manual.states.assign(61, Code::pinyinUnavailable);
    budget = startupBudget(Source::manual);
    require(awaitReady(manual, manual, budget) == Code::pinyinUnavailable &&
            manual.now().time_since_epoch() == 3s, "manual startup timeout");

    FakeDesktop logon;
    logon.states.assign(1201, Code::shellUnavailable);
    budget = startupBudget(Source::logon);
    require(awaitReady(logon, logon, budget) == Code::shellUnavailable &&
            logon.now().time_since_epoch() == 60s, "logon startup timeout");

    FakeDesktop terminal{{Code::unsupportedWindows}};
    budget = startupBudget(Source::manual);
    require(awaitReady(terminal, terminal, budget) == Code::unsupportedWindows &&
            terminal.now() == Clock::time_point{}, "no wait on an unsupported OS");
}
} // namespace

int wmain(int argc, wchar_t** argv) {
    if (argc == 2 && std::wstring_view(argv[1]) == L"--window-switch") return windowSwitchTest();
    if (argc == 3 && std::wstring_view(argv[1]) == L"--peer")
        return editorPeer(wcstoul(argv[2], nullptr, 10));
    if (argc != 1) return 2;

    static_assert(oppositeMode(0) == 0x401 && oppositeMode(0x401) == 0);
    static_assert(!oppositeMode(-1) && !oppositeMode(1) && !oppositeMode(0x400) && !oppositeMode(0x409));
    static_assert(waitWithoutLimit(Code::desktopUnavailable) && waitWithoutLimit(Code::controlsHeld));
    static_assert(!waitWithoutLimit(Code::shellUnavailable) && !waitWithoutLimit(Code::pinyinUnavailable));
    static_assert(retryStartup(Code::shellUnavailable) && retryStartup(Code::pinyinUnavailable));
    static_assert(!retryStartup(Code::writeFailed) && !retryStartup(Code::unsupportedWindows));

    testReadiness();
    constexpr auto full = "open select rename toggle cancel close";
    const auto verify = [](Code failure, const char* steps, bool name, bool closed) {
        FakeTarget target;
        target.failure = failure;
        Result result;
        const auto code = applyPatch(target, result);
        require(code == failure, "preserve the failed step");
        require(target.steps == steps, steps);
        require(result.nameVerified == name, "verify original name");
        require(result.viewClosed == closed, "verify view closed");
    };
    verify(Code::ok, full, true, true);
    verify(Code::openFailed, "open ", false, false);
    verify(Code::selectionMissing, "open select close", false, true);
    verify(Code::focusFailed, "open select rename close", false, true);
    verify(Code::renameFailed, "open select rename cancel close", true, true);
    verify(Code::unsupportedMode, full, true, true);
    verify(Code::writeFailed, full, true, true);
    verify(Code::cancelFailed, full, false, true);
    verify(Code::nameChanged, full, false, true);
    verify(Code::closeFailed, full, true, false);
    FakeTarget stuck;
    stuck.badReadback = true;
    Result result;
    require(applyPatch(stuck, result) == Code::verificationFailed, "reject unchanged conversion mode");
    require(stuck.steps == full && result.nameVerified && result.viewClosed, "cleanup after invalid readback");
    puts("PASS: 5 readiness scenarios, conversion modes and 11 control-flow scenarios.");
    return 0;
}
