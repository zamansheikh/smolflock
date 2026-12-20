# Builds the Windows app and its installer: build\SmolFlock-<version>-Setup.exe
#
# Needs Flutter, Visual Studio with the C++ workload, and Inno Setup 7. $Version and
# $Define are only for try_update.ps1.
param(
    [string]$Iscc = "$env:ProgramFiles\Inno Setup 7\ISCC.exe",
    [string]$Version,
    [string[]]$Define = @()
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

Set-Location (Join-Path $PSScriptRoot '..\..')
$extra = @($Define | ForEach-Object { "--dart-define=$_" })
if ($Version) {
    $extra += "--build-name=$Version", "--dart-define=SMOLFLOCK_VERSION=$Version"
} else {
    $Version = (Select-String -Path pubspec.yaml -Pattern '^version: ([0-9.]+)').Matches[0].Groups[1].Value
}
flutter build windows --release @extra
$release = Resolve-Path 'build\windows\x64\runner\Release'

# The Microsoft C++ runtime, so that the app also starts on a fresh Windows.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -property installationPath
$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory |
    Sort-Object FullName | Select-Object -Last 1
foreach ($dll in 'msvcp140.dll', 'msvcp140_1.dll', 'msvcp140_2.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    Copy-Item (Join-Path $crt.FullName $dll) $release
}

& $Iscc "/DAppVersion=$Version" "/DSourceDir=$release" (Join-Path $PSScriptRoot 'smolflock.iss')
Write-Output "build\SmolFlock-$Version-Setup.exe"
