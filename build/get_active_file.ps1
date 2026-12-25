[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SolutionRoot,
    [string]$OverrideFile,
    [string]$FallbackFile,
    [string]$OutputFile,
    [switch]$AllowFallback
)

$ErrorActionPreference = 'Stop'

if ($OutputFile -and (Test-Path -LiteralPath $OutputFile -PathType Leaf)) {
    Remove-Item -LiteralPath $OutputFile -Force -ErrorAction SilentlyContinue
}

function Write-ResolvedResult([string]$Path) {
    if ($OutputFile) {
        $outDir = Split-Path -Parent $OutputFile
        if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
            New-Item -ItemType Directory -Force -Path $outDir | Out-Null
        }
        [System.IO.File]::WriteAllText($OutputFile, $Path, [System.Text.UTF8Encoding]::new($false))
    }
    else {
        Write-Output $Path
    }
}

$Root = [System.IO.Path]::GetFullPath($SolutionRoot).TrimEnd('\', '/')
$ValidExts = @('.cpp', '.cc', '.cxx')

function Test-ValidSource([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    $ext = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
    if ($ValidExts -notcontains $ext) { return $false }
    $full = [System.IO.Path]::GetFullPath($Path)
    $buildDir = (Join-Path $Root 'build').TrimEnd('\', '/') + '\'
    if ($full.StartsWith($buildDir, [System.StringComparison]::OrdinalIgnoreCase)) { return $false }
    return $true
}

if ($OverrideFile) {
    $full = [System.IO.Path]::GetFullPath($OverrideFile)
    if (-not (Test-ValidSource $full)) {
        [Console]::Error.WriteLine("error : Invalid C++ source file: $full")
        exit 1
    }
    Write-ResolvedResult $full
    exit 0
}

$csharpSource = @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Threading;

public static class VsActiveFileFinder
{
    [DllImport("ole32.dll")]
    private static extern int GetRunningObjectTable(int reserved, out IRunningObjectTable prot);

    [DllImport("ole32.dll")]
    private static extern int CreateBindCtx(int reserved, out IBindCtx ppbc);

    [DllImport("ole32.dll")]
    private static extern int CoRegisterMessageFilter(IOleMessageFilter newFilter, out IOleMessageFilter oldFilter);

    [ComImport, Guid("00000016-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IOleMessageFilter
    {
        [PreserveSig]
        int HandleInComingCall(int dwCallType, IntPtr hTaskCaller, int dwTickCount, IntPtr lpInterfaceInfo);

        [PreserveSig]
        int RetryRejectedCall(IntPtr hTaskCallee, int dwTickCount, int dwRejectType);

        [PreserveSig]
        int MessagePending(IntPtr hTaskCallee, int dwTickCount, int dwPendingType);
    }

    private sealed class RetryMessageFilter : IOleMessageFilter
    {
        public int HandleInComingCall(int dwCallType, IntPtr hTaskCaller, int dwTickCount, IntPtr lpInterfaceInfo)
        {
            return 0; // SERVERCALL_ISHANDLED
        }

        public int RetryRejectedCall(IntPtr hTaskCallee, int dwTickCount, int dwRejectType)
        {
            if (dwRejectType == 2 && dwTickCount < 2000) // SERVERCALL_RETRYLATER
            {
                return 100;
            }
            return -1;
        }

        public int MessagePending(IntPtr hTaskCallee, int dwTickCount, int dwPendingType)
        {
            return 2; // PENDINGMSG_WAITDEFPROCESS
        }
    }

    private static bool IsCppOutsideBuild(string path, string root)
    {
        if (string.IsNullOrWhiteSpace(path) || !File.Exists(path)) return false;
        string ext = Path.GetExtension(path);
        if (!ext.Equals(".cpp", StringComparison.OrdinalIgnoreCase) &&
            !ext.Equals(".cc", StringComparison.OrdinalIgnoreCase) &&
            !ext.Equals(".cxx", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }
        string full = Path.GetFullPath(path);
        string buildPrefix = Path.GetFullPath(Path.Combine(root, "build")).TrimEnd('\\', '/') + "\\";
        if (full.StartsWith(buildPrefix, StringComparison.OrdinalIgnoreCase)) return false;
        return true;
    }

    private static string FindCppInProjectItems(dynamic items, string root, int depth)
    {
        if (items == null || depth > 6) return null;
        try
        {
            foreach (dynamic pi in items)
            {
                try
                {
                    short count = 0;
                    try { count = (short)pi.FileCount; } catch { count = 1; }
                    for (short i = 1; i <= count; i++)
                    {
                        string file = pi.get_FileNames(i);
                        if (IsCppOutsideBuild(file, root)) return Path.GetFullPath(file);
                    }
                }
                catch { }

                try
                {
                    string nested = FindCppInProjectItems(pi.ProjectItems, root, depth + 1);
                    if (nested != null) return nested;
                }
                catch { }
            }
        }
        catch { }
        return null;
    }

    private static string TryGetSelectedCpp(dynamic dte, string root)
    {
        try
        {
            dynamic sel = dte.SelectedItems;
            if (sel == null || sel.Count < 1) return null;
            dynamic item = sel.Item(1);
            try
            {
                dynamic projItem = item.ProjectItem;
                if (projItem != null)
                {
                    string file = projItem.get_FileNames(1);
                    if (IsCppOutsideBuild(file, root)) return Path.GetFullPath(file);
                    string nested = FindCppInProjectItems(projItem.ProjectItems, root, 1);
                    if (nested != null) return nested;
                }
            }
            catch { }

            try
            {
                dynamic proj = item.Project;
                if (proj != null)
                {
                    string found = FindCppInProjectItems(proj.ProjectItems, root, 0);
                    if (found != null) return found;
                }
            }
            catch { }
        }
        catch { }
        return null;
    }

    private static bool MatchesSolution(string solFullName, string root)
    {
        if (string.IsNullOrWhiteSpace(solFullName)) return false;
        string normSol = Path.GetFullPath(solFullName).TrimEnd('\\', '/');
        string normRoot = Path.GetFullPath(root).TrimEnd('\\', '/');
        return normSol.Equals(normRoot, StringComparison.OrdinalIgnoreCase) ||
               normSol.StartsWith(normRoot + "\\", StringComparison.OrdinalIgnoreCase);
    }

    public static string Find(string root, out bool isUnsaved, out string debugInfo)
    {
        isUnsaved = false;
        debugInfo = string.Empty;

        IOleMessageFilter oldFilter = null;
        bool registered = false;
        if (Thread.CurrentThread.GetApartmentState() == ApartmentState.STA)
        {
            CoRegisterMessageFilter(new RetryMessageFilter(), out oldFilter);
            registered = true;
        }

        try
        {
            IRunningObjectTable rot;
            if (GetRunningObjectTable(0, out rot) != 0)
            {
                debugInfo = "Could not access Windows Running Object Table.";
                return null;
            }

            IEnumMoniker enumMoniker;
            rot.EnumRunning(out enumMoniker);
            IMoniker[] monikers = new IMoniker[1];
            IBindCtx ctx;
            CreateBindCtx(0, out ctx);

            string fallbackActive = null;
            bool fallbackUnsaved = false;
            int foundInstances = 0;

            while (enumMoniker.Next(1, monikers, IntPtr.Zero) == 0)
            {
                string name;
                monikers[0].GetDisplayName(ctx, null, out name);
                if (name == null || name.IndexOf("VisualStudio.DTE", StringComparison.OrdinalIgnoreCase) < 0)
                {
                    continue;
                }

                foundInstances++;
                object obj;
                if (rot.GetObject(monikers[0], out obj) != 0 || obj == null) continue;

                try
                {
                    dynamic dte = obj;
                    string solPath = null;
                    try { solPath = dte.Solution != null ? (string)dte.Solution.FullName : null; } catch { }

                    string activePath = null;
                    bool activeSaved = true;
                    try
                    {
                        dynamic doc = dte.ActiveDocument;
                        if (doc != null)
                        {
                            activePath = (string)doc.FullName;
                            try { activeSaved = (bool)doc.Saved; } catch { activeSaved = true; }
                        }
                    }
                    catch { }

                    bool matches = MatchesSolution(solPath, root) ||
                        (!string.IsNullOrWhiteSpace(activePath) &&
                         Path.GetFullPath(activePath).StartsWith(Path.GetFullPath(root).TrimEnd('\\', '/') + "\\", StringComparison.OrdinalIgnoreCase));

                    bool solutionExplorerFocused = false;
                    try
                    {
                        dynamic win = dte.ActiveWindow;
                        if (win != null && ((string)win.ObjectKind).Equals("{3AE79031-E1BC-11D0-8F78-00A0C9110057}", StringComparison.OrdinalIgnoreCase))
                        {
                            solutionExplorerFocused = true;
                        }
                    }
                    catch { }

                    string selectedCpp = TryGetSelectedCpp(dte, root);
                    string chosen = null;
                    bool chosenUnsaved = false;

                    if (solutionExplorerFocused && selectedCpp != null)
                    {
                        chosen = selectedCpp;
                        if (activePath != null && string.Equals(Path.GetFullPath(activePath), selectedCpp, StringComparison.OrdinalIgnoreCase))
                        {
                            chosenUnsaved = !activeSaved;
                        }
                    }
                    else if (IsCppOutsideBuild(activePath, root))
                    {
                        chosen = Path.GetFullPath(activePath);
                        chosenUnsaved = !activeSaved;
                    }
                    else if (selectedCpp != null)
                    {
                        chosen = selectedCpp;
                    }

                    if (matches)
                    {
                        if (chosen != null)
                        {
                            isUnsaved = chosenUnsaved;
                            return chosen;
                        }
                        debugInfo = "Matching Visual Studio window found, but no .cpp file is open or selected.";
                    }
                    else if (fallbackActive == null && chosen != null)
                    {
                        fallbackActive = chosen;
                        fallbackUnsaved = chosenUnsaved;
                    }
                }
                catch (Exception ex)
                {
                    debugInfo = ex.Message;
                }
            }

            if (fallbackActive != null && foundInstances == 1)
            {
                isUnsaved = fallbackUnsaved;
                return fallbackActive;
            }

            if (string.IsNullOrEmpty(debugInfo))
            {
                debugInfo = foundInstances == 0
                    ? "No running Visual Studio instance found."
                    : "No matching Visual Studio window with a .cpp file open or selected was found.";
            }
            return null;
        }
        finally
        {
            if (registered)
            {
                IOleMessageFilter dummy;
                CoRegisterMessageFilter(oldFilter, out dummy);
            }
        }
    }
}
"@

if (-not ('VsActiveFileFinder' -as [type])) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($csharpSource))
        $hashHex = ([BitConverter]::ToString($hashBytes) -replace '-', '').Substring(0, 12)
    }
    finally {
        $sha.Dispose()
    }

    $toolsDir = Join-Path $Root 'build\out\tools'
    $dllPath = Join-Path $toolsDir "VsActiveFileFinder_$hashHex.dll"

    if (Test-Path -LiteralPath $dllPath -PathType Leaf) {
        try {
            Add-Type -Path $dllPath
        }
        catch {
            Remove-Item -LiteralPath $dllPath -Force -ErrorAction SilentlyContinue
        }
    }

    if (-not ('VsActiveFileFinder' -as [type])) {
        $savedLib = $env:LIB
        try {
            $env:LIB = $null
            if (-not (Test-Path -LiteralPath $toolsDir)) {
                New-Item -ItemType Directory -Force -Path $toolsDir | Out-Null
            }
            $tmpDll = Join-Path $toolsDir "VsActiveFileFinder_$hashHex.$PID.tmp.dll"
            Add-Type -TypeDefinition $csharpSource -ReferencedAssemblies Microsoft.CSharp -OutputAssembly $tmpDll
            try {
                if (-not (Test-Path -LiteralPath $dllPath -PathType Leaf)) {
                    Move-Item -LiteralPath $tmpDll -Destination $dllPath -Force
                }
                else {
                    Remove-Item -LiteralPath $tmpDll -Force -ErrorAction SilentlyContinue
                }
            }
            catch {
                Remove-Item -LiteralPath $tmpDll -Force -ErrorAction SilentlyContinue
            }

            if (Test-Path -LiteralPath $dllPath -PathType Leaf) {
                Add-Type -Path $dllPath
            }
            else {
                Add-Type -TypeDefinition $csharpSource -ReferencedAssemblies Microsoft.CSharp
            }
        }
        finally {
            $env:LIB = $savedLib
        }
    }
}

$unsaved = $false
$info = ''
$result = [VsActiveFileFinder]::Find($Root, [ref]$unsaved, [ref]$info)

if (-not $result -and $AllowFallback) {
    if ($FallbackFile -and (Test-Path -LiteralPath $FallbackFile -PathType Leaf)) {
        $candidate = ([System.IO.File]::ReadAllText($FallbackFile)).Trim()
        if (Test-ValidSource $candidate) {
            $result = [System.IO.Path]::GetFullPath($candidate)
            [Console]::Error.WriteLine("warning : Using last active file for CLI build: $result")
        }
    }

    if (-not $result) {
        $firstCpp = Get-ChildItem -LiteralPath $Root -Recurse -File |
            Where-Object {
                ($ValidExts -contains $_.Extension.ToLowerInvariant()) -and
                ($_.FullName.Substring($Root.Length).TrimStart('\', '/') -notmatch '^(build|out|\.vs|\.git)(?:[\\/]|$)')
            } |
            Sort-Object FullName |
            Select-Object -First 1

        if ($firstCpp) {
            $result = $firstCpp.FullName
            [Console]::Error.WriteLine("warning : Using fallback source file for CLI build: $result")
        }
    }
}

if (-not $result) {
    [Console]::Error.WriteLine("error : Could not determine the active .cpp file. $info")
    exit 1
}

if ($unsaved) {
    [Console]::Error.WriteLine("warning : '$result' has unsaved changes. Press Ctrl+S before running so changes are included.")
}

Write-ResolvedResult $result
