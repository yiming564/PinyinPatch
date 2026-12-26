#Requires -Version 7.2
# Provision the compiler in the workspace, without file associations or an uninstall entry.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$tools = Join-Path (Split-Path -Parent $PSScriptRoot) '.local/tools'
$destination = Join-Path $tools 'inno-7.1.1'
$setup = Join-Path $tools 'innosetup-7.1.1-x64.exe'
$url = 'https://github.com/jrsoftware/issrc/releases/download/is-7_1_1/innosetup-7.1.1-x64.exe'
$sha256 = '8a5a6711c3766a6e5fb74f280ba0e3551e719ce94538d901fdbd1f8f9920b3f0'

New-Item -ItemType Directory -Path $tools -Force | Out-Null
if (-not (Test-Path -LiteralPath $setup -PathType Leaf)) {
    Invoke-WebRequest -Uri $url -OutFile $setup -TimeoutSec 180
}
if ((Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash -ne $sha256) {
    throw "Unexpected Inno Setup installer digest. Check $setup before retrying."
}
$signature = Get-AuthenticodeSignature -LiteralPath $setup
if ($signature.Status -ne 'Valid' -or
    $signature.SignerCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false) -cne 'Pyrsys B.V.') {
    throw 'Unable to verify the Inno Setup publisher.'
}
$arguments = @('/PORTABLE=1', '/CURRENTUSER', '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART',
               '/NOCLOSEAPPLICATIONS', '/SP-', ('/DIR="{0}"' -f $destination))
$process = Start-Process -FilePath $setup -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
if ($process.ExitCode -ne 0 -or -not (Test-Path -LiteralPath "$destination/ISCC.exe" -PathType Leaf)) {
    throw "Inno Setup compiler provisioning failed ($($process.ExitCode))."
}
Write-Host "Inno Setup compiler: $destination/ISCC.exe"
