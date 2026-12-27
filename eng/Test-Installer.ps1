#Requires -Version 7.2
# Smoke-test the real installer with unique identities. No production path, task or app is launched.
[CmdletBinding()]
param([switch] $TestTasks)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$suffix = '-Test-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
$product = "PinyinPatch$suffix"
$defaultTarget = Join-Path $env:LOCALAPPDATA "Programs\$product"
$target = $defaultTarget
$menu = Join-Path ([Environment]::GetFolderPath('Programs')) "拼好英 · $product.lnk"
$legacyMenu = Join-Path ([Environment]::GetFolderPath('Programs')) "$product.lnk"
$desktop = Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) "拼好英 · $product.lnk"
$key = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\yiming564.$($product)_is1"
$work = "$root/artifacts/installer-tests/$suffix"
$payload = "$root/artifacts/PinyinPatch-win-x64"
$version = (Get-Content -LiteralPath "$root/VERSION" -Raw).Trim()
$uninstaller = Join-Path $target 'unins000.exe'
$folder = $null
$inspector = "$root/tests/PinyinPatch.Tests/bin/x64/Release/net10.0-windows/PinyinPatch.Tests.exe"
$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$name = "PinyinPatch-$sid$suffix"

function Invoke-Setup([string] $Exe, [string] $Label, [switch] $ShouldFail, [switch] $WithProgress,
                      [string[]] $Options = @()) {
    $mode = if ($WithProgress) { '/SILENT' } else { '/VERYSILENT' }
    $arguments = @('/SP-', $mode, '/SUPPRESSMSGBOXES', '/NORESTART', ('/LOG="{0}\{1}.log"' -f $work, $Label))
    if (!$TestTasks -and $Exe -ne $uninstaller -and !($Options -match '^/TASKS=')) {
        $arguments += '/MERGETASKS="!startup"'
    }
    $arguments += $Options
    # Wait for the entire process tree, including Inno's second-phase uninstaller.
    $process = Start-Process -FilePath $Exe -ArgumentList $arguments -PassThru -WindowStyle Hidden -Wait
    if (($process.ExitCode -ne 0) -ne $ShouldFail.IsPresent) {
        throw "$Label returned $($process.ExitCode). See $work."
    }
}

function Assert-Link([string] $Path, [bool] $Expected) {
    if ((Test-Path -LiteralPath $Path) -ne $Expected) { throw "Unexpected shortcut state: $Path" }
    if (!$Expected) { return }
    $shell = New-Object -ComObject Shell.Application
    $item = $shell.NameSpace([IO.Path]::GetDirectoryName($Path)).ParseName([IO.Path]::GetFileName($Path))
    $link = $item.GetLink
    if ($link.Path -ne "$target\PinyinPatch.exe" -or $link.WorkingDirectory -ne $target -or $link.Arguments) {
        throw "Invalid shortcut: $Path (target='$($link.Path)', working directory='$($link.WorkingDirectory)', expected='$target')."
    }
}

function Assert-Installed([string] $Expected, [bool] $MenuLink = $true, [bool] $DesktopLink = $true) {
    $entry = Get-ItemProperty -LiteralPath $key
    if ($entry.DisplayVersion -cne $Expected -or $entry.DisplayName -cne "拼好英 · $product" -or
        $entry.Publisher -cne 'yiming564' -or $entry.InstallLocation.TrimEnd('\') -ne $target -or
        $entry.UninstallString.Trim('"') -ne $uninstaller -or -not $entry.QuietUninstallString.Contains('/SILENT')) {
        throw 'Unexpected Apps and Features registration.'
    }
    foreach ($file in 'PinyinPatch.exe', 'PinyinPatch.Core.exe', 'LICENSE', 'THIRD-PARTY-NOTICES.txt') {
        if ((Get-FileHash -LiteralPath "$payload/$file").Hash -ne (Get-FileHash -LiteralPath "$target/$file").Hash) {
            throw "Incorrect installed file: $file."
        }
    }
    Assert-Link $menu $MenuLink
    Assert-Link $desktop $DesktopLink
    if (Get-Process -Name 'PinyinPatch','PinyinPatch.Core' -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -like "$target\*" }) { throw 'Silent setup launched the app.' }
}

function Assert-Uninstalled([switch] $PreExistingDirectory) {
    foreach ($item in $menu, $legacyMenu, $desktop, $key) {
        if (Test-Path -LiteralPath $item) { throw "Left behind after uninstall: $item." }
    }
    if ($PreExistingDirectory) {
        if (!(Test-Path -LiteralPath $target -PathType Container) -or (Get-ChildItem -LiteralPath $target -Force)) {
            throw 'The pre-existing empty directory should remain empty.'
        }
    } elseif (Test-Path -LiteralPath $target) { throw "Unexpected installation directory: $target" }
}

function Find-TestTask {
    try { return $folder.GetTask($name) }
    catch { if ($_.Exception.HResult -ne -2147024894 -and $_.Exception.InnerException?.HResult -ne -2147024894) { throw } }
}

function Assert-Task([bool] $Expected) {
    if (!$TestTasks) { return }
    if ($Expected) {
        & $inspector --check-installer-task "$target\PinyinPatch.Core.exe" $suffix
        if ($LASTEXITCODE) { throw 'The panel did not recognize the installed logon task.' }
    } elseif ($null -ne (Find-TestTask)) { throw 'Unexpected logon task.' }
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
    if (!(Test-Path -LiteralPath $inspector)) { throw 'Build the Release tests before checking installer tasks.' }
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
    Assert-Task $true
    if ($TestTasks) { $initialXml = (Find-TestTask).Xml }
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
    Invoke-Setup $current 'relocate' -Options ('/DIR="{0}\Moved"' -f $work) -ShouldFail
    Assert-Installed $version
    if (Test-Path -LiteralPath "$work/Moved/PinyinPatch.exe") { throw 'Upgrade created a second installation.' }
    Invoke-Setup $current 'only-menu' -Options '/TASKS="startmenu"'
    Assert-Installed $version $true $false
    Assert-Task $false
    # An installation from 0.2.0 has only the English Start menu shortcut.
    Move-Item -LiteralPath $menu -Destination $legacyMenu
    Invoke-Setup $current 'remember-menu'
    Assert-Installed $version $true $false
    if (Test-Path -LiteralPath $legacyMenu) { throw 'The old Start menu entry was duplicated.' }
    Assert-Task $false
    $options = if ($TestTasks) { '/TASKS="startup,desktopicon"' } else { '/TASKS="desktopicon"' }
    Invoke-Setup $current 'only-desktop' -Options $options
    Assert-Installed $version $false $true
    Assert-Task $true
    if ($TestTasks) {
        # Simulate a change from the panel after the installer saved its preferences.
        $folder.DeleteTask($name, 0)
        Invoke-Setup $current 'keep-startup-off'
        Assert-Task $false
        Invoke-Setup $current 'enable-startup' -Options '/MERGETASKS="startup"'
        Assert-Task $true
    }
    Invoke-Setup $uninstaller 'uninstall'
    Assert-Uninstalled
    Assert-Task $false
    Write-Host 'PASS: fresh defaults, upgrade, repair, task selection, downgrade and relocation guards.'

    $target = Join-Path $work '自定义路径 & Test 🧪'
    $uninstaller = Join-Path $target 'unins000.exe'
    $directory = '/DIR="{0}"' -f $target
    New-Item -ItemType Directory -Path $target | Out-Null
    $marker = Join-Path $target 'keep.txt'
    Set-Content -LiteralPath $marker -Value 'test'
    Invoke-Setup $current 'non-empty' -Options $directory -ShouldFail
    if ((Get-Content -LiteralPath $marker) -ne 'test' -or (Test-Path -LiteralPath $key)) {
        throw 'Setup modified an occupied folder.'
    }
    Remove-Item -LiteralPath $marker
    Invoke-Setup $old 'custom' -Options $directory, '/TASKS=""'
    Assert-Installed '0.0.0' $false $false
    Assert-Task $false
    Invoke-Setup $current 'custom-upgrade'
    Assert-Installed $version $false $false
    Assert-Task $false
    Invoke-Setup $current 'custom-options' -Options $options
    Assert-Installed $version $false $true
    Assert-Task $true
    # Check a filename outside common ANSI code pages even on a Chinese OS.
    $fixture = Join-Path $work '拼好英 🧪.lnk'
    Copy-Item -LiteralPath $desktop -Destination $fixture
    Assert-Link $fixture $true
    Invoke-Setup $uninstaller 'custom-remove'
    Assert-Uninstalled -PreExistingDirectory
    Assert-Task $false
    Write-Host 'PASS: occupied directory, empty custom directory, no options, upgrade in place and cleanup.'

    $target = $defaultTarget
    $uninstaller = Join-Path $target 'unins000.exe'
    # A shortcut can point at another program even if its file name matches.
    Copy-Item -LiteralPath $fixture -Destination $desktop
    Remove-Item -LiteralPath $fixture
    $foreignHash = (Get-FileHash -LiteralPath $desktop).Hash
    try {
        Invoke-Setup $current 'foreign-link' -Options '/TASKS="desktopicon"'
        Assert-Task $false
        if ((Get-FileHash -LiteralPath $desktop).Hash -ne $foreignHash) { throw 'Overwrote a foreign shortcut.' }
        Invoke-Setup $uninstaller 'remove-foreign-link'
        if ((Get-FileHash -LiteralPath $desktop).Hash -ne $foreignHash) { throw 'Removed a foreign shortcut.' }
    } finally {
        if ((Test-Path -LiteralPath $desktop) -and (Get-FileHash -LiteralPath $desktop).Hash -eq $foreignHash) {
            Remove-Item -LiteralPath $desktop
        }
    }
    Assert-Uninstalled
    Write-Host 'PASS: legacy shortcut migrated and unrelated shortcut preserved.'
    if ($TestTasks) {
        foreach ($scenario in 'portable', 'foreign') {
            if ($scenario -eq 'portable') {
                New-TestTask (Join-Path $payload 'PinyinPatch.Core.exe') $source
            } else {
                New-TestTask "$target\PinyinPatch.Core.exe" 'https://example.org/unrelated'
            }
            $initialXml = (Find-TestTask).Xml
            Invoke-Setup $current "install-$scenario"
            Assert-Installed $version
            if ((Find-TestTask).Xml -cne $initialXml) { throw "Setup changed a $scenario task." }
            Invoke-Setup $uninstaller "uninstall-$scenario"
            Assert-Uninstalled
            if ((Find-TestTask).Xml -cne $initialXml) { throw "Changed a $scenario task." }
            $folder.DeleteTask($name, 0)
        }
        Write-Host 'PASS: owned task removed, portable and unrelated tasks preserved.'
    }
    Write-Host 'PASS: per-user install, payload, both shortcuts, registration and removal.'
    Remove-Item -LiteralPath $old, $current
}
finally {
    if ((Test-Path -LiteralPath $key) -and (Test-Path -LiteralPath $uninstaller -PathType Leaf)) {
        Invoke-Setup $uninstaller 'cleanup'
    }
    if ($TestTasks -and $null -ne (Find-TestTask)) { $folder.DeleteTask($name, 0) }
}
