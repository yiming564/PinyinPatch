#Requires -Version 7.2
[CmdletBinding()]
param([Parameter(Mandatory)][string] $Tag)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if ($Tag -cnotmatch '^v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$') { throw 'Expected a vMAJOR.MINOR.PATCH tag.' }
$version = $Tag.Substring(1)
if (-not (Test-Path -LiteralPath "$root/VERSION") -or
    (Get-Content -Raw -LiteralPath "$root/VERSION").Trim() -cne $version) {
    throw 'The tag does not match the approved VERSION file.'
}
if ((git -C $root log -1 --format=%s) -cne "chore(release): $version") { throw 'Not a release commit.' }
$files = git -C $root diff-tree --no-commit-id --name-only -r HEAD
if ($LASTEXITCODE -ne 0 -or 'VERSION' -notin $files -or 'CHANGELOG.md' -notin $files) {
    throw 'The release commit must update VERSION and CHANGELOG.md together.'
}
$history = Get-Content -Raw -LiteralPath "$root/CHANGELOG.md"
$pattern = '(?ms)^## ' + [regex]::Escape($version) + ' - \d{4}-\d\d-\d\d\r?\n(.+?)(?=^## |\z)'
$section = [regex]::Match($history, $pattern)
if (-not $section.Success -or -not $section.Groups[1].Value.Trim()) { throw 'Missing release notes.' }
if ((Get-Content -Raw -LiteralPath "$root/docs/adrs/README.md") -match '(?m)^\|.*\|\s*Unreleased\s*\|') {
    throw 'Record the first release of each ADR before tagging.'
}
New-Item -ItemType Directory -Path "$root/artifacts" -Force | Out-Null
Set-Content -LiteralPath "$root/artifacts/release-notes.md" -Value $section.Groups[1].Value.Trim() -Encoding utf8NoBOM
