#define WIN32_LEAN_AND_MEAN
#define NOMINMAX

#include <conio.h>
#include <cstdio>
#include <cstdlib>
#include <cwchar>
#include <io.h>
#include <iostream>
#include <windows.h>
#include <tlhelp32.h>

#ifndef APP_SOURCE_FILE
#define APP_SOURCE_FILE "Program"
#endif

namespace
{
bool IsParentVsDebugConsole()
{
    const DWORD selfPid = GetCurrentProcessId();
    HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snapshot == INVALID_HANDLE_VALUE)
    {
        return false;
    }

    PROCESSENTRY32W entry{};
    entry.dwSize = sizeof(entry);
    DWORD parentPid = 0;

    if (Process32FirstW(snapshot, &entry))
    {
        do
        {
            if (entry.th32ProcessID == selfPid)
            {
                parentPid = entry.th32ParentProcessID;
                break;
            }
        } while (Process32NextW(snapshot, &entry));
    }

    bool isVsConsole = false;
    if (parentPid != 0 && Process32FirstW(snapshot, &entry))
    {
        do
        {
            if (entry.th32ProcessID == parentPid)
            {
                isVsConsole = (_wcsicmp(entry.szExeFile, L"VsDebugConsole.exe") == 0);
                break;
            }
        } while (Process32NextW(snapshot, &entry));
    }

    CloseHandle(snapshot);
    return isVsConsole;
}

bool CursorAtLineStart()
{
    HANDLE out = GetStdHandle(STD_OUTPUT_HANDLE);
    if (out == INVALID_HANDLE_VALUE)
    {
        return false;
    }

    CONSOLE_SCREEN_BUFFER_INFO info{};
    if (!GetConsoleScreenBufferInfo(out, &info))
    {
        return false;
    }

    return info.dwCursorPosition.X == 0;
}

void PrintFooter()
{
    std::cout.flush();
    std::fflush(stdout);

    if (CursorAtLineStart())
    {
        std::cout << "\n----------------------------------------\n";
    }
    else
    {
        std::cout << "\n\n----------------------------------------\n";
    }

    const bool interactive = (_isatty(_fileno(stdin)) != 0);
    const bool waitForKey = interactive && (IsDebuggerPresent() || !IsParentVsDebugConsole());

    std::cout << "Program executed.\n";
    if (waitForKey)
    {
        std::cout << "Press any key to close..." << std::flush;
        (void)_getch();
    }
    else
    {
        std::cout.flush();
    }
}

struct ConsoleDecorator
{
    ConsoleDecorator()
    {
        SetConsoleTitleA(APP_SOURCE_FILE);
        if (HWND hwnd = GetConsoleWindow())
        {
            ShowWindow(hwnd, SW_MAXIMIZE);
        }

        std::atexit(PrintFooter);
    }
};

ConsoleDecorator g_consoleDecorator;
} // namespace
