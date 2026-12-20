# Installs an old version, offers it a new one, and checks that it updates itself and
# starts again. An update that does not work would leave people behind for good.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Set-Location (Join-Path $PSScriptRoot '..\..')

$try = New-Item -ItemType Directory -Force 'build\try-update'
$keyFile = Join-Path $try 'key.yaml'
Push-Location ..
$key = dart run tools/sign_release.dart new-key $keyFile | Select-Object -Last 1
Pop-Location
$define = @(
    'SMOLFLOCK_UPDATE_URL=http://localhost:4799/update.json',
    "SMOLFLOCK_UPDATE_KEY=$key",
    'SMOLFLOCK_TRY_UPDATE=true'
)
foreach ($version in '0.0.1', '99.0.0') {
    & (Join-Path $PSScriptRoot 'build_installer.ps1') -Version $version -Define $define
}
Copy-Item 'build\SmolFlock-99.0.0-Setup.exe' $try
Push-Location ..
dart run tools/sign_release.dart $try.FullName $keyFile 'http://localhost:4799' '99.0.0+99'
Pop-Location
Remove-Item $keyFile

$server = Start-Process python -ArgumentList '-m', 'http.server', '4799', '--bind', '127.0.0.1' `
    -WorkingDirectory $try.FullName -PassThru -RedirectStandardError 'build\try-update-server.log'
$installer = Start-Process 'build\SmolFlock-0.0.1-Setup.exe' -PassThru -Wait `
    -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/CURRENTUSER'
if ($installer.ExitCode -ne 0) { throw "The installer ended with $($installer.ExitCode)" }
$folder = Join-Path $env:LOCALAPPDATA 'Programs\SmolFlock'
$exe = Join-Path $folder 'SmolFlock.exe'
$old = Start-Process $exe -PassThru

$new = $null
foreach ($i in 1..60) {
    Start-Sleep 2
    $new = Get-Process SmolFlock -ErrorAction SilentlyContinue | Where-Object { $_.Id -ne $old.Id }
    if ($new) { break }
}
Start-Sleep 5
Get-Content 'build\try-update-server.log'
$version = (Get-Item $exe).VersionInfo.ProductVersion
Write-Output "Installed: $version, the old one has ended: $($old.HasExited), running: $($new.Id)"
Stop-Process $server
if (-not $new -or $new.HasExited -or $version -notlike '99.0.0*') { throw 'It did not update itself' }
Stop-Process $new
Start-Sleep 2
Start-Process (Join-Path $folder 'unins000.exe') -Wait -ArgumentList '/VERYSILENT'
Remove-Item 'build\SmolFlock-0.0.1-Setup.exe', 'build\SmolFlock-99.0.0-Setup.exe'
Write-Output 'Updated itself and started again.'
