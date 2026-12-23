<#
.SYNOPSIS
    Compiles and runs a single C++ file with MSVC (Visual Studio 2026 v145, C++20).
    Build outputs are stored outside Desktop/Google Drive in %LOCALAPPDATA%\JAI_CPP_Build.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Source,
    [string]$OutExe,
    [switch]$BuildOnly,
    [switch]$ExternalCmd,
    [switch]$Release,
    [switch]$DryRunLauncher
)

$ErrorActionPreference = 'Stop'

$Source = [System.IO.Path]::GetFullPath($Source)
if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) {
    Write-Host "ERROR: Source file not found: $Source" -ForegroundColor Red
    exit 1
}

$Ext = [System.IO.Path]::GetExtension($Source).ToLowerInvariant()
if ($Ext -notin @('.cpp', '.cc', '.cxx')) {
    Write-Host "ERROR: Unsupported file extension '$Ext'. Expected .cpp, .cc, or .cxx." -ForegroundColor Red
    exit 1
}

function Import-MsvcEnvironment {
    if (Get-Command 'cl.exe' -ErrorAction SilentlyContinue) {
        return
    }

    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vsPath = $null
    if (Test-Path -LiteralPath $vswhere) {
        $vsPath = (& $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath | Select-Object -First 1)
    }
    if (-not $vsPath) {
        $fallback = 'C:\Program Files\Microsoft Visual Studio\18\Community'
        if (Test-Path -LiteralPath $fallback) {
            $vsPath = $fallback
        }
    }
    if (-not $vsPath) {
        throw 'Visual Studio C++ x64 build tools (cl.exe) were not found.'
    }

    $vcvars = Join-Path $vsPath 'VC\Auxiliary\Build\vcvars64.bat'
    if (-not (Test-Path -LiteralPath $vcvars)) {
        throw "vcvars64.bat not found at: $vcvars"
    }

    $envLines = cmd.exe /s /c "`"$vcvars`" >nul && set"
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to initialize MSVC environment via $vcvars"
    }

    foreach ($line in $envLines) {
        $eq = $line.IndexOf('=')
        if ($eq -gt 0) {
            $name = $line.Substring(0, $eq)
            $value = $line.Substring($eq + 1)
            [System.Environment]::SetEnvironmentVariable($name, $value, 'Process')
        }
    }

    if (-not (Get-Command 'cl.exe' -ErrorAction SilentlyContinue)) {
        throw 'cl.exe is still unavailable after loading vcvars64.bat.'
    }
}

Import-MsvcEnvironment

$Root = Split-Path -Parent $PSScriptRoot
$BuildRoot = Join-Path $env:LOCALAPPDATA 'JAI_CPP_Build'
$ObjDir = Join-Path $BuildRoot 'obj'
$OutDir = Join-Path $BuildRoot 'out'

foreach ($dir in @($BuildRoot, $ObjDir, $OutDir)) {
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
}

$SourceDir = Split-Path -Parent $Source
$FileName = [System.IO.Path]::GetFileName($Source)

if ($OutExe) {
    $Exe = [System.IO.Path]::GetFullPath($OutExe)
    $ExeParent = Split-Path -Parent $Exe
    if (-not (Test-Path -LiteralPath $ExeParent)) {
        New-Item -ItemType Directory -Force -Path $ExeParent | Out-Null
    }
    $ArtifactBase = [System.IO.Path]::GetFileNameWithoutExtension($Exe)
}
else {
    $RelPath = if ($Source.StartsWith($Root, [System.StringComparison]::OrdinalIgnoreCase)) {
        $Source.Substring($Root.Length).TrimStart('\', '/')
    }
    else {
        $FileName
    }
    $SafeRel = ($RelPath -replace '[\\/]', '__' -replace '[<>:"|?*()]', '_' -replace '\s+', '_')
    $ArtifactBase = [System.IO.Path]::GetFileNameWithoutExtension($SafeRel)
    $Exe = Join-Path $OutDir "$ArtifactBase.exe"
}

$ExeDir = Split-Path -Parent $Exe
$Pdb = Join-Path $ExeDir "$ArtifactBase.pdb"
$Obj = Join-Path $ObjDir "$ArtifactBase.obj"
$CompilePdb = Join-Path $ObjDir "$ArtifactBase.compile.pdb"
$TempExe = "$Exe.tmp.exe"

if ($OutExe) {
    foreach ($stale in @($Pdb, $CompilePdb)) {
        if (Test-Path -LiteralPath $stale) {
            Remove-Item -LiteralPath $stale -Force -ErrorAction SilentlyContinue
        }
    }
}
if (Test-Path -LiteralPath $TempExe) {
    Remove-Item -LiteralPath $TempExe -Force -ErrorAction SilentlyContinue
}

$ClArgs = @(
    '/nologo'
    '/std:c++20'
    '/W4'
    '/sdl'
    '/permissive-'
    '/utf-8'
    '/EHsc'
    '/diagnostics:caret'
    '/D_CONSOLE'
    '/DUNICODE'
    '/D_UNICODE'
)
if ($Release) {
    $ClArgs += @('/O2', '/Oi', '/MD', '/DNDEBUG')
}
else {
    $ClArgs += @('/Zi', '/Od', '/RTC1', '/MDd', '/D_DEBUG')
}

$ClArgs += @(
    "/Fo$Obj"
    "/Fd$CompilePdb"
    "/Fe$TempExe"
    $Source
    '/link'
    '/INCREMENTAL:NO'
    '/SUBSYSTEM:CONSOLE'
)
if (-not $Release) {
    $ClArgs += @('/DEBUG', "/PDB:$Pdb")
}

$clOutput = & cl.exe @ClArgs 2>&1
$compileExit = $LASTEXITCODE

foreach ($line in $clOutput) {
    $text = "$line"
    if ($compileExit -eq 0 -and $text.Trim() -eq $FileName) {
        continue
    }
    Write-Host $text
}

if ($compileExit -ne 0) {
    if (Test-Path -LiteralPath $TempExe) {
        Remove-Item -LiteralPath $TempExe -Force -ErrorAction SilentlyContinue
    }
    Write-Host ""
    Write-Host "Compilation failed for $FileName (exit code $compileExit)." -ForegroundColor Red
    exit $compileExit
}

Move-Item -Force -LiteralPath $TempExe -Destination $Exe

if ($BuildOnly) {
    Write-Host "Built: $Exe" -ForegroundColor Green
    exit 0
}

if ($ExternalCmd) {
    $LauncherDir = Join-Path $env:TEMP 'vs_cpp_runner'
    if (-not (Test-Path -LiteralPath $LauncherDir)) {
        New-Item -ItemType Directory -Force -Path $LauncherDir | Out-Null
    }

    Get-ChildItem -LiteralPath $LauncherDir -Filter 'run_*.cmd' -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-1) } |
        Remove-Item -Force -ErrorAction SilentlyContinue

    $LauncherCmd = Join-Path $LauncherDir ("run_{0}_{1}.cmd" -f $PID, (Get-Random))
    $EscDir = $SourceDir.Replace('%', '%%')
    $EscExe = $Exe.Replace('%', '%%')
    $EscName = $FileName.Replace('%', '%%')

    $BatchLines = @(
        '@echo off'
        'chcp 65001 >nul'
        "cd /d `"$EscDir`""
        "echo === $EscName ==="
        'echo.'
        "`"$EscExe`""
        'set "EC=%ERRORLEVEL%"'
        'echo.'
        'echo ----------------------------------------'
        'echo Program exited with code %EC%'
    )
    [System.IO.File]::WriteAllLines($LauncherCmd, $BatchLines, [System.Text.UTF8Encoding]::new($false))

    if ($DryRunLauncher) {
        Write-Output $LauncherCmd
        exit 0
    }

    $WtPath = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\wt.exe'
    if (-not (Test-Path -LiteralPath $WtPath)) {
        $WtCmd = Get-Command 'wt.exe' -ErrorAction SilentlyContinue
        $WtPath = if ($WtCmd) { $WtCmd.Source } else { $null }
    }

    if ($WtPath) {
        $TabTitle = $FileName -replace ';', ''
        & $WtPath -w 0 new-tab --title $TabTitle --suppressApplicationTitle -p 'Command Prompt' cmd.exe /k $LauncherCmd
        if ($LASTEXITCODE -eq 0) {
            exit 0
        }
    }

    Start-Process -FilePath 'cmd.exe' -ArgumentList '/k', $LauncherCmd -WorkingDirectory $SourceDir
    exit 0
}

Push-Location -LiteralPath $SourceDir
try {
    & $Exe
    $runExit = $LASTEXITCODE
}
finally {
    Pop-Location
}

exit $runExit
