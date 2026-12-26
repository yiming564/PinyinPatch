#Requires -Version 7.2
[CmdletBinding()]
param(
    [ValidateSet('Build', 'Test', 'Package')][string] $Target = 'Test',
    [ValidateSet('Debug', 'Release')][string] $Configuration = 'Release',
    [switch] $NoRestore
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not $IsWindows -or -not [Environment]::Is64BitProcess) { throw 'Run in 64-bit PowerShell 7 on Windows.' }
if ($Target -eq 'Package' -and $Configuration -ne 'Release') { throw 'Only Release builds may be packaged.' }

function Invoke-Checked([string] $Command, [string[]] $Arguments) {
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed with exit code $LASTEXITCODE." }
}

function Test-CoreBinary([string] $Path, [string] $VisualStudio) {
    $version = (Get-Content -Raw -LiteralPath (Join-Path $VisualStudio 'VC/Auxiliary/Build/Microsoft.VCToolsVersion.default.txt')).Trim()
    $dumpbin = Join-Path $VisualStudio "VC/Tools/MSVC/$version/bin/Hostx64/x64/dumpbin.exe"
    $headers = & $dumpbin /nologo /headers $Path | Out-String
    if ($LASTEXITCODE -ne 0 -or $headers -notmatch '8664 machine' -or $headers -notmatch '2 subsystem \(Windows GUI\)') {
        throw 'Core must be a GUI-subsystem x64 binary.'
    }
    $imports = & $dumpbin /nologo /dependents $Path | Out-String
    if ($LASTEXITCODE -ne 0 -or $imports -notmatch 'IMM32\.dll' -or
        $imports -match 'MSVCP\d|VCRUNTIME|ucrtbase|api-ms-win-crt|coreclr|mscoree|WindowsAppRuntime|Microsoft\.UI') {
        throw 'Core must be independent of the VC++, .NET and WinUI runtimes.'
    }
    Write-Host "Core: x64, GUI, static CRT, $((Get-Item -LiteralPath $Path).Length) bytes."
}

Push-Location (Join-Path $PSScriptRoot '..')
try {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
    $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath -utf8
    if (-not $vs) { throw 'Install Visual Studio with Desktop development with C++.' }
    $msbuild = Join-Path $vs 'MSBuild/Current/Bin/amd64/MSBuild.exe'
    $panel = 'src/PinyinPatch/PinyinPatch.csproj'
    $tests = 'tests/PinyinPatch.Tests/PinyinPatch.Tests.csproj'
    $common = @('-p:Platform=x64', "-p:Configuration=$Configuration", '-nologo', '-v:minimal', '-nr:false')
    $managed = $common + @('--no-restore', '-p:UseSharedCompilation=false')
    if (-not $NoRestore) {
        Invoke-Checked dotnet @('restore', $panel, '--locked-mode', '-p:Platform=x64')
        if ($Target -ne 'Build') { Invoke-Checked dotnet @('restore', $tests, '-p:Platform=x64') }
    }
    Invoke-Checked $msbuild (@('src/PinyinPatch.Core/PinyinPatch.Core.vcxproj') + $common)
    $core = "src/PinyinPatch.Core/bin/x64/$Configuration/PinyinPatch.Core.exe"
    Test-CoreBinary $core $vs
    Invoke-Checked dotnet (@('build', $panel) + $managed)
    if ($Target -ne 'Build') {
        Invoke-Checked $msbuild (@('tests/PinyinPatch.Core.Tests/PinyinPatch.Core.Tests.vcxproj') + $common)
        Invoke-Checked "./tests/PinyinPatch.Core.Tests/bin/x64/$Configuration/PinyinPatch.Core.Tests.exe" @()
        Invoke-Checked dotnet (@('build', $tests) + $managed)
        Invoke-Checked "./tests/PinyinPatch.Tests/bin/x64/$Configuration/net10.0-windows/PinyinPatch.Tests.exe" @()
    }
    if ($Target -eq 'Package') {
        Invoke-Checked dotnet (@('publish', $panel, '-o', 'artifacts/publish', '--no-build') + $managed)
        & (Join-Path $PSScriptRoot 'Package.ps1')
    }
}
finally { Pop-Location }
