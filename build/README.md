# `build\` — Visual Studio 2026 Solution Setup

Everything for building, running, and debugging your C++ files lives inside this folder so the root folder stays clean.

## Contents

- `CPP.slnx` — Visual Studio 2026 solution (open this instead of the raw folder).
- `projects\ActiveFile.vcxproj` — Single default startup project that compiles whichever `.cpp` file is currently open/selected.
- `projects\C1_*.vcxproj` — Per-file projects for IntelliSense and browsing in Solution Explorer (auto-managed by `sync_projects.ps1`).
- `get_active_file.ps1` — Finds the active/selected `.cpp` file from the running Visual Studio window (`VisualStudio.DTE`).
- `console_decorator.cpp` — Adds the source filename window title, maximized console, and exit footer.
- `sync_projects.ps1` / `Sync Projects.cmd` — Scans all `.cpp` files outside `build\` and updates `CPP.slnx` and `projects\` (always keeps `ActiveFile.vcxproj` at the top).
- `out\` — Compiled `.exe`, `.obj`, and `.pdb` outputs (gitignored).
- `..\.clang-format` / `..\.editorconfig` — Formatting rules at the repository root so Visual Studio applies them to all `.cpp` files.

## Daily Workflow

1. Open **`build\CPP.slnx`** in Visual Studio 2026 (`ActiveFile` is the startup project — you don't need to switch startup projects).
2. Click any `.cpp` tab (or select a `.cpp` file in **Solution Explorer**).
3. Click **`▷`** (**`Ctrl+F5`**) to auto-compile and **run** that file, or **`▶ Local Windows Debugger`** (**`F5`**) to auto-compile and **debug** it with breakpoints.
4. On compile errors, Visual Studio opens the **Error List** and stops — never runs a stale executable.
5. For a brand-new `.cpp` file not yet in the solution, press **`Ctrl+S`** before running/debugging; run **`build\Sync Projects.cmd`** whenever you want IntelliSense/Solution Explorer updated after adding, renaming, or deleting `.cpp` files.
