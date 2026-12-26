#Requires -Version 7.2
using namespace System.IO
using namespace System.IO.Compression
using namespace System.Text

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$publish = Join-Path $root 'artifacts/publish'
$portable = Join-Path $root 'artifacts/PinyinPatch-win-x64'
$packages = Join-Path $root 'artifacts/packages'
New-Item -ItemType Directory -Path $portable, $packages -Force | Out-Null
$version = if (Test-Path -LiteralPath "$root/VERSION") { (Get-Content -Raw -LiteralPath "$root/VERSION").Trim() }
           else { 'Unreleased' }
if ($version -ne 'Unreleased' -and $version -notmatch '^\d+\.\d+\.\d+$') { throw 'Invalid release version.' }

function Write-Notices {
    $assets = Get-Content -Raw -LiteralPath "$root/src/PinyinPatch/obj/project.assets.json" | ConvertFrom-Json -AsHashtable
    $runtime = $assets.project.frameworks.Values.downloadDependencies |
        Where-Object { $_.name -eq 'Microsoft.NETCore.App.Runtime.win-x64' } | Select-Object -First 1
    $runtimeVersion = $runtime.version.TrimStart('[').Split(',')[0]
    $sources = @($assets.libraries.Keys | Where-Object { $_ -match '^Microsoft\.(WindowsAppSDK\.|Web\.WebView2/)' })
    $sources += "Microsoft.NETCore.App.Runtime.win-x64/$runtimeVersion"
    $output = [StringBuilder]::new()
    $seen = @{}
    foreach ($package in $sources) {
        $dir = $assets.packageFolders.Keys | ForEach-Object { Join-Path $_ $package } |
            Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if (-not $dir) { throw "Missing NuGet package $package." }
        [void]$output.AppendLine("===== $package =====")
        $files = Get-ChildItem -LiteralPath $dir -File | Where-Object { $_.Name -match '(license|notice).*\.txt$' }
        if (-not $files) { throw "No license text found in $package." }
        foreach ($file in $files) {
            $hash = (Get-FileHash -LiteralPath $file.FullName).Hash
            if ($seen.ContainsKey($hash)) {
                [void]$output.AppendLine("$($file.Name) - see $($seen[$hash]) above.")
            } else {
                $seen[$hash] = $package
                [void]$output.AppendLine([File]::ReadAllText($file.FullName))
            }
        }
        [void]$output.AppendLine()
    }
    [File]::WriteAllText("$portable/THIRD-PARTY-NOTICES.txt", $output.ToString())
}

function New-Distribution([string] $Product, [string[]] $Files) {
    $label = if ($version -eq 'Unreleased') { '' } else { "-v$version" }
    $path = Join-Path $packages "$Product$label-win-x64.zip"
    $file = [File]::Open($path, [FileMode]::Create, [FileAccess]::Write)
    try {
        $zip = [ZipArchive]::new($file, [ZipArchiveMode]::Create)
        try {
            foreach ($name in $Files) {
                [void][ZipFileExtensions]::CreateEntryFromFile($zip, "$portable/$name", $name, [CompressionLevel]::Optimal)
            }
        } finally { $zip.Dispose() }
    } finally { $file.Dispose() }

    # Check the archive itself, including all file contents, before issuing a checksum.
    $zip = [ZipFile]::OpenRead($path)
    try {
        if ($zip.Entries.Count -ne $Files.Count) { throw "Unexpected contents in $path." }
        foreach ($name in $Files) {
            $stream = $zip.GetEntry($name).Open()
            try { $actual = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash }
            finally { $stream.Dispose() }
            if ($actual -ne (Get-FileHash -LiteralPath "$portable/$name").Hash) { throw "Mismatch in $name." }
        }
    } finally { $zip.Dispose() }
    Write-Host "Verified $path"
    return "$((Get-FileHash -LiteralPath $path).Hash.ToLowerInvariant())  $([Path]::GetFileName($path))"
}

foreach ($name in @('PinyinPatch.exe', 'PinyinPatch.Core.exe')) {
    $exe = Get-Item -LiteralPath "$publish/$name"
    if ($exe.VersionInfo.ProductVersion -ne $version) { throw "Unexpected product version on $name." }
    Copy-Item -LiteralPath $exe.FullName -Destination $portable -Force
}
if ((Get-FileHash "$portable/PinyinPatch.Core.exe").Hash -ne
    (Get-FileHash "$root/src/PinyinPatch.Core/bin/x64/Release/PinyinPatch.Core.exe").Hash) {
    throw 'Core does not match the tested build.'
}
Copy-Item -LiteralPath "$root/LICENSE" -Destination $portable -Force
Copy-Item -LiteralPath "$root/docs/portable.txt" -Destination "$portable/README.txt" -Force
Write-Notices
$baseFiles = @('PinyinPatch.Core.exe', 'LICENSE', 'README.txt')
$checksums = @(
    New-Distribution 'PinyinPatch' ($baseFiles + @('PinyinPatch.exe', 'THIRD-PARTY-NOTICES.txt'))
    New-Distribution 'PinyinPatch.Core' $baseFiles
)
if ($version -ne 'Unreleased') {
    $installer = & "$PSScriptRoot/New-Installer.ps1" -Version $version
    $digest = (Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash
    $checksums += "$($digest.ToLowerInvariant())  $([Path]::GetFileName($installer))"
}
Set-Content -LiteralPath "$packages/SHA256SUMS.txt" -Value $checksums -Encoding ascii
if ($version -ne 'Unreleased') { & "$PSScriptRoot/New-WinGetManifest.ps1" -PackageDirectory $packages }
