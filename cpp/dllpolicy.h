// SPDX-License-Identifier: Apache-2.0
#pragma once
#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
// Dynamic resolution avoids introducing post-XP imports. This cannot protect
// dependencies which the OS has already loaded before entering main().
static bool restrictDllSearch(){
 HMODULE kernel=GetModuleHandleW(L"kernel32.dll");if(!kernel)return false;
 typedef BOOL (WINAPI *SetDirs)(DWORD);
 typedef BOOL (WINAPI *SetDir)(LPCWSTR);
 SetDirs modern=reinterpret_cast<SetDirs>(GetProcAddress(kernel,"SetDefaultDllDirectories"));
 if(modern)return modern(0x00000200|0x00000800)!=FALSE; // application and System32 only
 SetDir legacy=reinterpret_cast<SetDir>(GetProcAddress(kernel,"SetDllDirectoryW"));
 return legacy&&legacy(L"")!=FALSE; // XP fallback removes CWD, not the entire PATH
}
#else
static bool restrictDllSearch(){return true;}
#endif
