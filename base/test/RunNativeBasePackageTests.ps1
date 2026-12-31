# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$PackageVersion,
    [string]$PackageDirectory,
    [string]$CppWinRTDirectory,
    [string]$MsBuildPath
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
if (!$PackageDirectory) { $PackageDirectory = Join-Path $repoRoot 'BuildOutput' }
if (!$MsBuildPath) {
    $installation = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -prerelease -requires Microsoft.Component.MSBuild -property installationPath
    $MsBuildPath = Join-Path $installation 'MSBuild\Current\Bin\MSBuild.exe'
}
if (!$CppWinRTDirectory) {
    $version = & $MsBuildPath "$repoRoot\build\RestoreWinAppSDKDependencies.proj" /nologo /getProperty:MicrosoftWindowsCppWinRTVersion
    if ($LASTEXITCODE -ne 0) { throw 'Could not evaluate the CppWinRT tool version.' }
    $CppWinRTDirectory = "$repoRoot\packages\Microsoft.Windows.CppWinRT.$version"
}
$run = Join-Path ([System.IO.Path]::GetTempPath()) ("WindowsAppSDK.Base.Tests\" + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $run -Force
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::ExtractToDirectory(
    "$PackageDirectory\Microsoft.WindowsAppSDK.Base.$PackageVersion.nupkg", "$run\package")
& cmake -S "$PSScriptRoot\NativeBaseOnly" -B "$run\build" -A x64 `
    "-DMicrosoft.WindowsAppSDK.Base_DIR=$run\package\build\cmake" "-D_cppwinrt=$CppWinRTDirectory\bin\cppwinrt.exe"
if ($LASTEXITCODE -ne 0) { throw 'Native Base-only CMake configuration failed.' }
& cmake --build "$run\build" --config Debug
if ($LASTEXITCODE -ne 0) { throw 'Native Base-only CMake build failed.' }
foreach ($unwanted in @('Microsoft.WindowsAppRuntime.Foundation.dll', 'Microsoft.WindowsAppRuntime.Bootstrap.dll', 'Microsoft.UI.Windowing.Core.dll')) {
    if (Test-Path -LiteralPath "$run\build\Debug\$unwanted") { throw "Unexpected native Base-only payload: $unwanted" }
}
& "$run\build\Debug\NativeBaseOnly.exe"
if ($LASTEXITCODE -ne 0) { throw 'Native Base-only runtime test failed.' }
$previousErrorActionPreference = $ErrorActionPreference
try {
    $ErrorActionPreference = 'Continue'
    $diagnostic = & cmake -S "$PSScriptRoot\NativeBaseOnly" -B "$run\missing-runtime" -A x64 `
        "-DMicrosoft.WindowsAppSDK.Base_DIR=$run\package\build\cmake" "-D_cppwinrt=$CppWinRTDirectory\bin\cppwinrt.exe" `
        -DBASE_TEST_SELF_CONTAINED=OFF '-DCMAKE_DISABLE_FIND_PACKAGE_Microsoft.WindowsAppSDK.Runtime=TRUE' 2>&1 | Out-String
    $diagnosticExitCode = $LASTEXITCODE
} finally {
    $ErrorActionPreference = $previousErrorActionPreference
}
if ($diagnosticExitCode -eq 0 -or $diagnostic -notmatch 'require\s+Microsoft\.WindowsAppSDK\.Runtime') {
    throw "Expected an actionable framework-dependent Runtime package diagnostic.`n$diagnostic"
}
$global:LASTEXITCODE = 0
Write-Output 'PASS: CMake diagnoses missing framework-dependent Runtime package'
Write-Output "PASS: real CMake Base-only consumer; artifacts: $run"
