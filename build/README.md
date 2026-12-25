# `build\` — Visual Studio 2026 Solution Setup

Everything for building and running your C++ files lives inside this folder so the root folder stays clean.

## Contents

- `CPP.slnx` — Visual Studio 2026 solution (double-click to open).
- `projects\` — One tiny `.vcxproj` per `.cpp` file (auto-managed by `sync_projects.ps1`).
- `out\` — Compiled `.exe`, `.obj`, and `.pdb` outputs (gitignored).
- `sync_projects.ps1` / `Sync Projects.cmd` — Scans all `.cpp` files outside `build\` and updates `CPP.slnx` and `projects\`.
- `.clang-format` / `.editorconfig` — Formatting rules.

## Daily Workflow

1. Open **`build\CPP.slnx`** in Visual Studio 2026.
2. In **Solution Explorer**, right-click the project you want (`C1_2`, `C1_square`, etc.) → **Set as Startup Project**.
3. Click **`▶ Local Windows Debugger`** (`F5`) to auto-recompile and debug with breakpoints, or **`▷`** (`Ctrl+F5`) to auto-recompile and run.
4. On compile errors, Visual Studio opens the **Error List** and stops (`doNotLaunch`) — never runs a stale executable.
5. After adding, renaming, or deleting `.cpp` files, double-click **`build\Sync Projects.cmd`** (then click Reload if Visual Studio prompts).
