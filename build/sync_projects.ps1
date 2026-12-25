<#
.SYNOPSIS
    Scans all .cpp files outside build\ and keeps build\CPP.slnx and build\projects\*.vcxproj in sync.
    Run this (or double-click "Sync Projects.cmd") whenever you add, rename, or delete .cpp files.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$BuildDir = $PSScriptRoot
$Root = Split-Path -Parent $BuildDir
$ProjectsDir = Join-Path $BuildDir 'projects'
$SlnxPath = Join-Path $BuildDir 'CPP.slnx'

if (-not (Test-Path -LiteralPath $ProjectsDir)) {
    New-Item -ItemType Directory -Force -Path $ProjectsDir | Out-Null
}

function ConvertTo-XmlText([string]$Value) {
    return [System.Security.SecurityElement]::Escape($Value)
}

function Get-DeterministicGuid([string]$Key) {
    $md5 = [System.Security.Cryptography.MD5]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Key.ToLowerInvariant())
        $hash = $md5.ComputeHash($bytes)
        return ([guid]::new($hash)).ToString('D').ToUpperInvariant()
    }
    finally {
        $md5.Dispose()
    }
}

function Get-SanitizedName([string]$Raw) {
    $name = ($Raw -replace '[^A-Za-z0-9_-]+', '_') -replace '_+', '_'
    $name = $name.Trim('_')
    if (-not $name) { $name = 'Program' }
    if ($name -match '^\d') { $name = "P_$name" }
    return $name
}

# Collect all .cpp / .cc / .cxx files outside build\, .vs\, .git\, out\
$validExts = @('.cpp', '.cc', '.cxx')
$cppFiles = Get-ChildItem -LiteralPath $Root -Recurse -File |
    Where-Object {
        $rel = $_.FullName.Substring($Root.Length).TrimStart('\', '/')
        ($validExts -contains $_.Extension.ToLowerInvariant()) -and
        ($rel -notmatch '^(build|out|\.vs|\.git)(?:[\\/]|$)')
    } |
    Sort-Object FullName

$usedNames = @{}
$entries = @()

foreach ($file in $cppFiles) {
    $rel = $file.FullName.Substring($Root.Length).TrimStart('\', '/')
    $relDir = Split-Path -Parent $rel
    $stem = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)

    if (-not $relDir) {
        $rawName = $stem
    }
    else {
        $leafDir = Split-Path -Leaf $relDir
        $rawName = "${leafDir}_${stem}"
    }

    $projName = Get-SanitizedName $rawName
    if ($usedNames.ContainsKey($projName.ToLowerInvariant())) {
        $fullNoExt = [System.IO.Path]::ChangeExtension($rel, $null).TrimEnd('.')
        $projName = Get-SanitizedName $fullNoExt
    }
    $suffix = 2
    $baseProjName = $projName
    while ($usedNames.ContainsKey($projName.ToLowerInvariant())) {
        $projName = "${baseProjName}_${suffix}"
        $suffix++
    }
    $usedNames[$projName.ToLowerInvariant()] = $true

    $guid = Get-DeterministicGuid $rel
    $projPath = Join-Path $ProjectsDir "$projName.vcxproj"
    $relSrcFromProj = "..\..\$rel"
    $xmlSrc = ConvertTo-XmlText $relSrcFromProj
    $xmlName = ConvertTo-XmlText $projName
    $escapedFileName = $file.Name.Replace('\', '\\').Replace('"', '\"')
    $xmlFileMacro = ConvertTo-XmlText "`"/DAPP_SOURCE_FILE=\`"$escapedFileName\`"`""

    $vcxproj = @"
<?xml version="1.0" encoding="utf-8"?>
<Project DefaultTargets="Build" xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
  <ItemGroup Label="ProjectConfigurations">
    <ProjectConfiguration Include="Debug|x64">
      <Configuration>Debug</Configuration>
      <Platform>x64</Platform>
    </ProjectConfiguration>
    <ProjectConfiguration Include="Release|x64">
      <Configuration>Release</Configuration>
      <Platform>x64</Platform>
    </ProjectConfiguration>
  </ItemGroup>
  <PropertyGroup Label="Globals">
    <VCProjectVersion>18.0</VCProjectVersion>
    <ProjectGuid>{$guid}</ProjectGuid>
    <Keyword>Win32Proj</Keyword>
    <RootNamespace>$xmlName</RootNamespace>
    <ProjectName>$xmlName</ProjectName>
    <WindowsTargetPlatformVersion>10.0</WindowsTargetPlatformVersion>
  </PropertyGroup>
  <Import Project="`$(VCTargetsPath)\Microsoft.Cpp.Default.props" />
  <PropertyGroup Condition="'`$(Configuration)|`$(Platform)'=='Debug|x64'" Label="Configuration">
    <ConfigurationType>Application</ConfigurationType>
    <UseDebugLibraries>true</UseDebugLibraries>
    <PlatformToolset>v145</PlatformToolset>
    <CharacterSet>Unicode</CharacterSet>
  </PropertyGroup>
  <PropertyGroup Condition="'`$(Configuration)|`$(Platform)'=='Release|x64'" Label="Configuration">
    <ConfigurationType>Application</ConfigurationType>
    <UseDebugLibraries>false</UseDebugLibraries>
    <PlatformToolset>v145</PlatformToolset>
    <WholeProgramOptimization>true</WholeProgramOptimization>
    <CharacterSet>Unicode</CharacterSet>
  </PropertyGroup>
  <Import Project="`$(VCTargetsPath)\Microsoft.Cpp.props" />
  <ImportGroup Label="PropertySheets" Condition="'`$(Configuration)|`$(Platform)'=='Debug|x64'">
    <Import Project="`$(UserRootDir)\Microsoft.Cpp.`$(Platform).user.props" Condition="exists('`$(UserRootDir)\Microsoft.Cpp.`$(Platform).user.props')" Label="LocalAppDataPlatform" />
  </ImportGroup>
  <ImportGroup Label="PropertySheets" Condition="'`$(Configuration)|`$(Platform)'=='Release|x64'">
    <Import Project="`$(UserRootDir)\Microsoft.Cpp.`$(Platform).user.props" Condition="exists('`$(UserRootDir)\Microsoft.Cpp.`$(Platform).user.props')" Label="LocalAppDataPlatform" />
  </ImportGroup>
  <PropertyGroup Condition="'`$(Configuration)|`$(Platform)'=='Debug|x64'">
    <OutDir>`$(ProjectDir)..\out\bin\`$(Configuration)\`$(ProjectName)\</OutDir>
    <IntDir>`$(ProjectDir)..\out\obj\`$(Configuration)\`$(ProjectName)\</IntDir>
    <TargetName>`$(ProjectName)</TargetName>
  </PropertyGroup>
  <PropertyGroup Condition="'`$(Configuration)|`$(Platform)'=='Release|x64'">
    <OutDir>`$(ProjectDir)..\out\bin\`$(Configuration)\`$(ProjectName)\</OutDir>
    <IntDir>`$(ProjectDir)..\out\obj\`$(Configuration)\`$(ProjectName)\</IntDir>
    <TargetName>`$(ProjectName)</TargetName>
  </PropertyGroup>
  <ItemDefinitionGroup Condition="'`$(Configuration)|`$(Platform)'=='Debug|x64'">
    <ClCompile>
      <WarningLevel>Level4</WarningLevel>
      <SDLCheck>true</SDLCheck>
      <ConformanceMode>true</ConformanceMode>
      <LanguageStandard>stdcpp20</LanguageStandard>
      <PreprocessorDefinitions>_DEBUG;_CONSOLE;%(PreprocessorDefinitions)</PreprocessorDefinitions>
      <AdditionalOptions>/utf-8 /diagnostics:caret %(AdditionalOptions)</AdditionalOptions>
      <DebugInformationFormat>OldStyle</DebugInformationFormat>
      <ForceSynchronousPDBWrites>true</ForceSynchronousPDBWrites>
      <Optimization>Disabled</Optimization>
    </ClCompile>
    <Link>
      <SubSystem>Console</SubSystem>
      <GenerateDebugInformation>true</GenerateDebugInformation>
    </Link>
  </ItemDefinitionGroup>
  <ItemDefinitionGroup Condition="'`$(Configuration)|`$(Platform)'=='Release|x64'">
    <ClCompile>
      <WarningLevel>Level4</WarningLevel>
      <SDLCheck>true</SDLCheck>
      <ConformanceMode>true</ConformanceMode>
      <LanguageStandard>stdcpp20</LanguageStandard>
      <PreprocessorDefinitions>NDEBUG;_CONSOLE;%(PreprocessorDefinitions)</PreprocessorDefinitions>
      <AdditionalOptions>/utf-8 /diagnostics:caret %(AdditionalOptions)</AdditionalOptions>
      <DebugInformationFormat>OldStyle</DebugInformationFormat>
      <ForceSynchronousPDBWrites>true</ForceSynchronousPDBWrites>
      <FunctionLevelLinking>true</FunctionLevelLinking>
      <IntrinsicFunctions>true</IntrinsicFunctions>
    </ClCompile>
    <Link>
      <SubSystem>Console</SubSystem>
      <EnableCOMDATFolding>true</EnableCOMDATFolding>
      <OptimizeReferences>true</OptimizeReferences>
      <GenerateDebugInformation>true</GenerateDebugInformation>
    </Link>
  </ItemDefinitionGroup>
  <ItemGroup>
    <ClCompile Include="$xmlSrc" />
    <ClCompile Include="..\console_decorator.cpp">
      <AdditionalOptions>$xmlFileMacro %(AdditionalOptions)</AdditionalOptions>
    </ClCompile>
  </ItemGroup>
  <Import Project="`$(VCTargetsPath)\Microsoft.Cpp.targets" />
</Project>
"@

    $existing = if (Test-Path -LiteralPath $projPath) { [System.IO.File]::ReadAllText($projPath) } else { $null }
    if ($existing -ne $vcxproj) {
        [System.IO.File]::WriteAllText($projPath, $vcxproj, [System.Text.UTF8Encoding]::new($false))
        Write-Host "Updated project: $projName.vcxproj -> $rel"
    }

    $folderKey = if ($relDir) { '/' + ($relDir -replace '\\', '/') + '/' } else { '' }
    $entries += [pscustomobject]@{
        Name = $projName
        Guid = $guid
        Folder = $folderKey
        RelPath = "projects/$projName.vcxproj"
    }
}

# Remove stale .vcxproj files whose source .cpp no longer exists (keep ActiveFile.vcxproj)
$protectedFiles = @('activefile.vcxproj')
$validFiles = @($entries | ForEach-Object { "$($_.Name).vcxproj".ToLowerInvariant() }) + $protectedFiles
Get-ChildItem -LiteralPath $ProjectsDir -Filter '*.vcxproj' -File | ForEach-Object {
    if ($_.Name.ToLowerInvariant() -notin $validFiles) {
        Remove-Item -LiteralPath $_.FullName -Force
        $filtersFile = "$($_.FullName).filters"
        if (Test-Path -LiteralPath $filtersFile) { Remove-Item -LiteralPath $filtersFile -Force }
        $userFile = "$($_.FullName).user"
        if (Test-Path -LiteralPath $userFile) { Remove-Item -LiteralPath $userFile -Force }
        Write-Host "Removed stale project: $($_.Name)"
    }
}

# Build CPP.slnx grouped by Solution Folders
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('<Solution>')
[void]$sb.AppendLine('  <Configurations>')
[void]$sb.AppendLine('    <Platform Name="x64" />')
[void]$sb.AppendLine('  </Configurations>')

$activeProjPath = Join-Path $ProjectsDir 'ActiveFile.vcxproj'
if (Test-Path -LiteralPath $activeProjPath) {
    [void]$sb.AppendLine('  <Project Path="projects/ActiveFile.vcxproj" Id="9D5B6210-1A2E-4F3B-8C77-A1C7E5F0A001" />')
}

$rootEntries = @($entries | Where-Object { -not $_.Folder })
foreach ($e in $rootEntries) {
    [void]$sb.AppendLine("  <Project Path=`"$(ConvertTo-XmlText $e.RelPath)`" Id=`"$($e.Guid)`" />")
}

$folders = @($entries | Where-Object { $_.Folder } | Select-Object -ExpandProperty Folder -Unique | Sort-Object)
foreach ($folder in $folders) {
    [void]$sb.AppendLine("  <Folder Name=`"$(ConvertTo-XmlText $folder)`">")
    foreach ($e in ($entries | Where-Object { $_.Folder -eq $folder } | Sort-Object Name)) {
        [void]$sb.AppendLine("    <Project Path=`"$(ConvertTo-XmlText $e.RelPath)`" Id=`"$($e.Guid)`" />")
    }
    [void]$sb.AppendLine('  </Folder>')
}

[void]$sb.AppendLine('</Solution>')
$slnxContent = $sb.ToString()
$existingSlnx = if (Test-Path -LiteralPath $SlnxPath) { [System.IO.File]::ReadAllText($SlnxPath) } else { $null }
if ($existingSlnx -ne $slnxContent) {
    [System.IO.File]::WriteAllText($SlnxPath, $slnxContent, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Updated solution: build\CPP.slnx"
}

Write-Host "Synced $($entries.Count) C++ project(s) into build\CPP.slnx." -ForegroundColor Green
