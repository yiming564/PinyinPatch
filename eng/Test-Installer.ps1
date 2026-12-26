#Requires -Version 7.2
# Smoke-test the real installer with unique identities. No production path, task or app is launched.
[CmdletBinding()]
param([switch] $TestTasks)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$suffix = '-Test-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
$product = "PinyinPatch$suffix"
$target = Join-Path $env:LOCALAPPDATA "Programs\$product"
$link = Join-Path ([Environment]::GetFolderPath('Programs')) "$product.lnk"
$key = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\yiming564.$($product)_is1"
$work = "$root/artifacts/installer-tests/$suffix"
$payload = "$root/artifacts/PinyinPatch-win-x64"
$version = (Get-Content -LiteralPath "$root/VERSION" -Raw).Trim()
$uninstaller = Join-Path $target 'unins000.exe'
$folder = $null
$ownTask = $false
$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$name = "PinyinPatch-$sid$suffix"

function Invoke-Setup([string] $Exe, [string] $Label, [switch] $ShouldFail, [switch] $WithProgress) {
    $mode = if ($WithProgress) { '/SILENT' } else { '/VERYSILENT' }
    $arguments = @('/SP-', $mode, '/SUPPRESSMSGBOXES', '/NORESTART', ('/LOG="{0}\{1}.log"' -f $work, $Label))
    # Wait for the entire process tree, including Inno's second-phase uninstaller.
    $process = Start-Process -FilePath $Exe -ArgumentList $arguments -PassThru -WindowStyle Hidden -Wait
    if (($process.ExitCode -ne 0) -ne $ShouldFail.IsPresent) {
        throw "$Label returned $($process.ExitCode). See $work."
    }
}

function Assert-Installed([string] $Expected) {
    $entry = Get-ItemProperty -LiteralPath $key
    if ($entry.DisplayVersion -cne $Expected -or $entry.DisplayName -cne $product -or
        $entry.Publisher -cne 'yiming564' -or $entry.InstallLocation.TrimEnd('\') -ne $target -or
        $entry.UninstallString.Trim('"') -ne $uninstaller -or -not $entry.QuietUninstallString.Contains('/SILENT')) {
        throw 'Unexpected Apps and Features registration.'
    }
    foreach ($file in 'PinyinPatch.exe', 'PinyinPatch.Core.exe', 'LICENSE', 'THIRD-PARTY-NOTICES.txt') {
        if ((Get-FileHash -LiteralPath "$payload/$file").Hash -ne (Get-FileHash -LiteralPath "$target/$file").Hash) {
            throw "Incorrect installed file: $file."
        }
    }
    if (-not (Test-Path -LiteralPath $link) -or
        (New-Object -ComObject WScript.Shell).CreateShortcut($link).TargetPath -ne "$target\PinyinPatch.exe") {
        throw 'Missing or misdirected Start menu shortcut.'
    }
    if (Get-Process -Name 'PinyinPatch','PinyinPatch.Core' -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -like "$target\*" }) { throw 'Silent setup launched the app.' }
}

function Assert-Uninstalled {
    foreach ($item in $target, $link, $key) {
        if (Test-Path -LiteralPath $item) { throw "Left behind after uninstall: $item." }
    }
}

function Find-TestTask {
    try { return $folder.GetTask($name) }
    catch { if ($_.Exception.HResult -ne -2147024894 -and $_.Exception.InnerException?.HResult -ne -2147024894) { throw } }
}

function New-TestTask([string] $Command, [string] $Source) {
    $commandText = [Security.SecurityElement]::Escape($Command)
    $xml = @"
<Task version="1.3" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Author>PinyinPatch</Author><Source>$Source</Source></RegistrationInfo>
  <Triggers><LogonTrigger><Enabled>true</Enabled><UserId>$sid</UserId></LogonTrigger></Triggers>
  <Principals><Principal id="User"><UserId>$sid</UserId><LogonType>InteractiveToken</LogonType></Principal></Principals>
  <Settings><Enabled>false</Enabled></Settings>
  <Actions Context="User"><Exec><Command>$commandText</Command><Arguments>--logon</Arguments></Exec></Actions>
</Task>
"@
    $registered = $folder.RegisterTask($name, $xml, 2, $sid, $null, 3, $null)
    if ($registered.Enabled -or $registered.Name -cne $name) { throw 'Invalid test task.' }
}

Assert-Uninstalled
if ($TestTasks) {
    $scheduler = New-Object -ComObject 'Schedule.Service'
    $scheduler.Connect()
    $folder = $scheduler.GetFolder('\')
    if ($null -ne (Find-TestTask)) { throw 'Test task already exists.' }
}
$old = & "$PSScriptRoot/New-Installer.ps1" -Version '0.0.0' -TestSuffix $suffix
$current = & "$PSScriptRoot/New-Installer.ps1" -Version $version -TestSuffix $suffix
$source = 'https://github.com/yiming564/PinyinPatch'
Write-Host "Isolated test: $product"
try {
    Invoke-Setup $old 'install'
    Assert-Installed '0.0.0'
    if ($TestTasks) {
        if ($null -ne (Find-TestTask)) { throw 'The installer opted into automatic startup.' }
        New-TestTask "$target\PinyinPatch.Core.exe" $source
        $ownTask = $true
        $initialXml = (Find-TestTask).Xml
    }
    Invoke-Setup $current 'upgrade' -WithProgress
    Assert-Installed $version
    Invoke-Setup $current 'repair'
    Assert-Installed $version
    Invoke-Setup $old 'downgrade' -ShouldFail
    Assert-Installed $version
    if (-not (Select-String -LiteralPath "$work/downgrade.log" -Pattern 'PrepareToInstall failed' -Quiet)) {
        throw 'Downgrade was not rejected by the version check.'
    }
    if ($TestTasks -and (Find-TestTask).Xml -cne $initialXml) { throw 'Upgrade changed the logon task.' }
    Invoke-Setup $uninstaller 'uninstall'
    Assert-Uninstalled
    if ($TestTasks) {
        if ($null -ne (Find-TestTask)) { throw "The installed task was left behind. See $work." }
        $ownTask = $false
        foreach ($scenario in 'portable', 'foreign') {
            Invoke-Setup $current "install-$scenario"
            if ($scenario -eq 'portable') {
                New-TestTask (Join-Path $payload 'PinyinPatch.Core.exe') $source
            } else {
                New-TestTask "$target\PinyinPatch.Core.exe" 'https://example.org/unrelated'
            }
            $ownTask = $true
            $initialXml = (Find-TestTask).Xml
            Invoke-Setup $uninstaller "uninstall-$scenario"
            Assert-Uninstalled
            if ((Find-TestTask).Xml -cne $initialXml) { throw "Changed a $scenario task." }
            $folder.DeleteTask($name, 0)
            $ownTask = $false
        }
        Write-Host 'PASS: owned task removed, portable and unrelated tasks preserved.'
    }
    Write-Host 'PASS: per-user install, payload, shortcut, upgrade, repair, downgrade rejection and removal.'
    Remove-Item -LiteralPath $old, $current
}
finally {
    if ($ownTask -and $null -ne (Find-TestTask)) { $folder.DeleteTask($name, 0) }
    if ((Test-Path -LiteralPath $key) -and (Test-Path -LiteralPath $uninstaller -PathType Leaf)) {
        Invoke-Setup $uninstaller 'cleanup'
    }
}
