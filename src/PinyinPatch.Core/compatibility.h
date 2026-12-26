#pragma once

#include "win32.h"

namespace pp::compat {
// These identifiers are observations of Windows 11, not a Shell API contract.
inline constexpr wchar_t taskViewUri[] = L"shell:::{3080F90E-D7AD-11D9-BD98-0000947B0257}";
inline constexpr wchar_t taskViewButton[] = L"TaskViewButton";
inline constexpr wchar_t taskViewClass[] = L"XamlExplorerHostIslandWindow";
inline constexpr wchar_t inputSiteClass[] = L"Windows.UI.Input.InputSite.WindowClass";
inline constexpr wchar_t imeClass[] = L"IME";
inline constexpr wchar_t desktopList[] = L"DesktopsList";
inline constexpr wchar_t renameBox[] = L"VirtualDesktopCustomNameBlock";
inline constexpr wchar_t explorer[] = L"\\explorer.exe";
inline constexpr wchar_t taskbarClass[] = L"Shell_TrayWnd";

inline constexpr LANGID language = 0x0804;
inline constexpr GUID pinyinTip{0x81d4e9c9, 0x1d3b, 0x41bc, {0x9e,0x6c,0x4b,0x40,0xbf,0x79,0xe3,0x5e}};
inline constexpr GUID pinyinProfile{0xfa550b04, 0x5ad7, 0x411f, {0xa5,0xac,0xca,0x03,0x8e,0xc5,0x15,0xd7}};

inline constexpr WPARAM getOpen = 5;
inline constexpr WPARAM getConversion = 1;
inline constexpr WPARAM setConversion = 2;
inline constexpr int chinese = 0x401;
} // namespace pp::compat
