#Requires -Version 7.2
[CmdletBinding()]
param(
    [string] $PackageDirectory = "$PSScriptRoot/../artifacts/packages",
    [switch] $RequireValidation
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$version = (Get-Content -LiteralPath "$root/VERSION" -Raw).Trim()
if ($version -cnotmatch '^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$') { throw 'Invalid package version.' }
$id = 'yiming564.PinyinPatch'
$asset = "PinyinPatch-Setup-v$version-win-x64.exe"
$setup = Get-Item -LiteralPath (Join-Path $PackageDirectory $asset)
$hash = (Get-FileHash -LiteralPath $setup.FullName -Algorithm SHA256).Hash
$checksums = Get-Content -LiteralPath (Join-Path $PackageDirectory 'SHA256SUMS.txt')
if ($setup.VersionInfo.ProductVersion.Trim() -cne $version -or $setup.VersionInfo.ProductName.Trim() -cne 'PinyinPatch' -or
    "$($hash.ToLowerInvariant())  $asset" -cnotin $checksums) {
    throw 'The setup version, product or checksum does not match the release.'
}

$directory = "$root/artifacts/winget/manifests/y/yiming564/PinyinPatch/$version"
New-Item -ItemType Directory -Path $directory -Force | Out-Null
foreach ($name in "$id.yaml", "$id.installer.yaml", "$id.locale.zh-CN.yaml") {
    $template = Get-Content -Raw -LiteralPath "$root/installer/winget/$name.in"
    $text = $template.ReplaceLineEndings("`n").Replace('@VERSION@', $version).Replace('@SHA256@', $hash)
    if ($text -match '@[A-Z0-9]+@' -or -not $text.Contains("PackageIdentifier: $id`n") -or
        -not $text.Contains("PackageVersion: $version`n")) { throw "Invalid manifest: $name." }
    if ($name -eq "$id.installer.yaml" -and
        (-not $text.Contains("InstallerSha256: $hash`n") -or
         -not $text.Contains("InstallerUrl: https://github.com/yiming564/PinyinPatch/releases/download/v$version/$asset`n"))) {
        throw 'Unexpected installer URL or digest.'
    }
    Set-Content -LiteralPath "$directory/$name" -Value $text -Encoding utf8NoBOM -NoNewline
}
Write-Host "WinGet manifests: $directory"
$clientVersion = $null
if (Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue) {
    $client = & winget.exe --version
    if ($LASTEXITCODE -eq 0 -and $client -match '^v?(\d+\.\d+\.\d+)') {
        $clientVersion = [version]$Matches[1]
    }
}
if ($clientVersion -ge [version]'1.28.0') {
    & winget.exe validate --manifest $directory --disable-interactivity
    if ($LASTEXITCODE -ne 0) { throw "winget validate failed ($LASTEXITCODE)." }
} elseif ($RequireValidation) {
    throw 'WinGet 1.28 or later is required to validate before submission.'
} else {
    Write-Warning 'WinGet 1.28 or later is unavailable. Run winget validate before submission.'
}
