# CPP (Visual Studio 2026 — Open Folder Mode)

Your `.cpp` files sit right at the root of `C:\Users\Gandham\Desktop\JAI CODE\CPP`. Everything else lives in `build\` (except `.gitignore` and Visual Studio's hidden `.vs\` folder, which Visual Studio requires at root).

## Folder Layout

```text
CPP/
├── 1.cpp, 2.cpp, 3.cpp  # Your C++ files
├── .gitignore           # Ignores build binaries, VS caches, and OS clutter
├── build/               # run_cpp.ps1, debug_active.exe/.pdb, README.md, and config files
└── .vs/                 # Hidden by Visual Studio (tasks.vs.json, launch.vs.json + VS cache)
```

## Notes on Config Files in `build\`

- `build\run_cpp.ps1` compiles every `.cpp` file with MSVC `v145`, C++20 (`/std:c++20 /W4 /sdl /permissive- /utf-8`), regardless of where `CppProperties.json` sits.
- Visual Studio only auto-applies `CppProperties.json`, `.clang-format`, and `.editorconfig` to root `.cpp` files when those files are placed at the root. If you ever want custom C++20 IntelliSense/formatting auto-applied at root again, move those three back to `CPP\`.

## Run & Debug

- **Create a file**: Right-click `CPP` in Solution Explorer → **Add → New File...** (e.g., `4.cpp`).
- **Run**: Right-click any `.cpp` file → **Run C++ (Windows Terminal)** (or **Run C++ (Output Pane)**).
- **Debug (F5)**: Right-click the `.cpp` file → **Build Active C++ (for F5 Debug)**, select **Debug Active C++ (F5)** in **Select Startup Item...**, and press **F5**.
- **Clean**: Right-click the root `CPP` folder → **Clean C++ Build Cache** (only removes generated binaries/cache — keeps scripts and docs inside `build\`).
