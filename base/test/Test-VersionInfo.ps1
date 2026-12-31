# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.
[CmdletBinding()]
param([string]$OutputDirectory = (Join-Path $PSScriptRoot '..\..\BuildOutput\VersionInfoTests'))
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$generator = Join-Path $PSScriptRoot '..\build\GenerateVersionInfo.ps1'
foreach ($case in @(
        @{ Release = '2.7.3'; Runtime = '2.7.3.269'; Tag = 'experimental7H'; ShortTag = 'e7H'; Family = '2-experimental7H'; Main = '2-e7H' },
        @{ Release = '2.7.3'; Runtime = '2.7.3.269'; Tag = ''; ShortTag = ''; Family = '2'; Main = '2' },
        @{ Release = '1.8.0'; Runtime = '1.8.0.269'; Tag = 'preview'; ShortTag = 'p'; Family = '1.8-preview'; Main = '1.8-p' },
        @{ Release = '2.0.0'; Runtime = '2.0.0.65535'; Tag = 'pr.experimental7H'; ShortTag = 'p7H'; Family = '2-pr.experimental7H'; Main = '2-p7H' })) {
    & $generator -OutputDirectory $OutputDirectory -ReleaseVersion $case.Release -RuntimeVersion $case.Runtime `
        -VersionTag $case.Tag -VersionShortTag $case.ShortTag
    $info = Get-Content -LiteralPath "$OutputDirectory\WindowsAppSDK-VersionInfo.json" -Raw | ConvertFrom-Json
    if ($info.Runtime.Packages.Framework.PackageFamilyName -ne "Microsoft.WindowsAppRuntime.$($case.Family)_8wekyb3d8bbwe" -or
        $info.Runtime.Packages.Main.PackageFamilyName -ne "MicrosoftCorporationII.WinAppRuntime.Main.$($case.Main)_8wekyb3d8bbwe") {
        throw "Incorrect package family for $($case.Release), '$($case.Tag)'."
    }
    if ($info.Runtime.Version.DotQuadNumber -ne $case.Runtime) { throw 'MSIX version must not use the PE major-version offset.' }
    $header = Get-Content -LiteralPath "$OutputDirectory\WindowsAppSDK-VersionInfo.h" -Raw
    $managed = Get-Content -LiteralPath "$OutputDirectory\WindowsAppSDK-VersionInfo.cs" -Raw
    $number = $info.Runtime.Version.UInt64.ToString()
    if (!$header.Contains("UInt64 = ${number}ULL;") -or !$managed.Contains("UInt64 = ${number}UL;")) {
        throw 'Native and managed packed runtime versions must agree.'
    }
    if (!$header.Contains("#define WINDOWSAPPSDK_RELEASE_VERSION_TAG_W L`"$($case.Tag)`"")) {
        throw 'The generated version header must provide the version-tag macro consumed by native bootstrap initialization.'
    }
}
foreach ($invalid in @(
        @{ ReleaseVersion = [version]'65536.0.0'; RuntimeVersion = [version]'2.0.0.0' },
        @{ ReleaseVersion = [version]'2.0.0'; RuntimeVersion = [version]'2.0.0.65536' },
        @{ ReleaseVersion = [version]'2.0.0'; RuntimeVersion = [version]'2.0.0.0'; VersionTag = 'preview' },
        @{ ReleaseVersion = [version]'2.0.0'; RuntimeVersion = [version]'2.0.0.0'; Channel = "dev`ninvalid" })) {
    $failed = $false
    try { & $generator -OutputDirectory $OutputDirectory @invalid } catch { $failed = $true }
    if (!$failed) { throw 'Invalid version metadata was accepted.' }
}
Write-Output 'PASS: standalone version metadata, modern and legacy package identities, packed native/managed parity and invalid inputs'
