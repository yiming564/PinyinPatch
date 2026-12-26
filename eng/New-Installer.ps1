#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$')][string] $Version,
    [ValidatePattern('^-Test-[a-f0-9]{12}$')][string] $TestSuffix
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$compiler = Join-Path $root '.local/tools/inno-7.1.1/ISCC.exe'
if (-not (Test-Path -LiteralPath $compiler -PathType Leaf) -or
    (Get-FileHash -LiteralPath $compiler).Hash -ne 'E0F9F1DC32032650C6629F6DEE41EB6D20BA140E4E3C07C25D8A24F9BA781644') {
    throw 'Missing or unexpected Inno Setup compiler. Run ./eng/Install-InnoSetup.ps1.'
}
$destination = if ($TestSuffix) { "$root/artifacts/installer-tests/$TestSuffix" } else { "$root/artifacts/packages" }
New-Item -ItemType Directory -Path $destination -Force | Out-Null
$arguments = @('/Q', "/O$destination", "/DAppVersion=$Version")
if ($TestSuffix) { $arguments += "/DTestSuffix=$TestSuffix" }
& $compiler @arguments "$root/installer/PinyinPatch.iss" | Out-Host
if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed with exit code $LASTEXITCODE." }
$file = Get-Item -LiteralPath "$destination/PinyinPatch$TestSuffix-Setup-v$Version-win-x64.exe"
if ($file.VersionInfo.ProductVersion.Trim() -cne $Version -or
    $file.VersionInfo.ProductName.Trim() -cne "PinyinPatch$TestSuffix" -or
    $file.VersionInfo.CompanyName.Trim() -cne 'yiming564') { throw 'Incorrect setup metadata.' }
Write-Host "Verified $($file.FullName)"
return $file.FullName
