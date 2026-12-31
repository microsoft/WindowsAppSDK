# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutputDirectory,
    [Parameter(Mandatory)][version]$ReleaseVersion,
    [Parameter(Mandatory)][version]$RuntimeVersion,
    [string]$Channel = 'dev',
    [string]$VersionTag = '',
    [string]$VersionShortTag = '',
    [string]$Publisher = 'CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US',
    [string]$PublisherId = '8wekyb3d8bbwe'
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

foreach ($part in @($ReleaseVersion.Major, $ReleaseVersion.Minor, $ReleaseVersion.Build,
        $RuntimeVersion.Major, $RuntimeVersion.Minor, $RuntimeVersion.Build, $RuntimeVersion.Revision)) {
    if ($part -lt 0 -or $part -gt 65535) { throw 'Release and runtime version parts must fit in an unsigned 16-bit value.' }
}
foreach ($value in @($Channel, $VersionTag, $VersionShortTag, $Publisher, $PublisherId)) {
    if ($value -match '["\\\r\n]') { throw 'Version strings cannot contain quotes, backslashes, or newlines.' }
}
if ($VersionTag -ne '' -and $VersionShortTag -eq '') {
    throw 'A nonempty VersionTag requires the matching VersionShortTag.'
}
$tagSuffix = if ($VersionTag) { "-$VersionTag" } else { '' }
$shortTagSuffix = if ($VersionShortTag) { "-$VersionShortTag" } else { '' }
$familyVersion = if ($ReleaseVersion.Major -ge 2) { [string]$ReleaseVersion.Major } else { "$($ReleaseVersion.Major).$($ReleaseVersion.Minor)" }
$majorMinor = ([uint32]$ReleaseVersion.Major -shl 16) -bor [uint32]$ReleaseVersion.Minor
$runtimeUInt64 = ([uint64]$RuntimeVersion.Major -shl 48) -bor ([uint64]$RuntimeVersion.Minor -shl 32) -bor
    ([uint64]$RuntimeVersion.Build -shl 16) -bor [uint64]$RuntimeVersion.Revision
$information = [ordered]@{
    Release = [ordered]@{
        Major = [uint16]$ReleaseVersion.Major; Minor = [uint16]$ReleaseVersion.Minor
        Patch = [uint16]$ReleaseVersion.Build; MajorMinor = [uint32]$majorMinor
        Channel = $Channel; VersionTag = $VersionTag; VersionShortTag = $VersionShortTag
    }
    Runtime = [ordered]@{
        Identity = [ordered]@{ Publisher = $Publisher; PublisherId = $PublisherId }
        Version = [ordered]@{
            Major = [uint16]$RuntimeVersion.Major; Minor = [uint16]$RuntimeVersion.Minor
            Build = [uint16]$RuntimeVersion.Build; Revision = [uint16]$RuntimeVersion.Revision
            UInt64 = [uint64]$runtimeUInt64; DotQuadString = $RuntimeVersion.ToString()
            DotQuadNumber = $RuntimeVersion.ToString()
        }
        Packages = [ordered]@{
            Framework = [ordered]@{ PackageFamilyName = "Microsoft.WindowsAppRuntime.${familyVersion}${tagSuffix}_$PublisherId" }
            Main = [ordered]@{ PackageFamilyName = "MicrosoftCorporationII.WinAppRuntime.Main.${familyVersion}${shortTagSuffix}_$PublisherId" }
            Singleton = [ordered]@{ PackageFamilyName = "MicrosoftCorporationII.WinAppRuntime.Singleton${shortTagSuffix}_$PublisherId" }
        }
    }
}
$header = [System.Collections.Generic.List[string]]::new()
$managed = [System.Collections.Generic.List[string]]::new()
$header.Add('// Copyright (c) Microsoft Corporation. Licensed under the MIT License.')
$header.Add('#pragma once')
$managed.Add('// Copyright (c) Microsoft Corporation. Licensed under the MIT License.')

function Write-VersionScope {
    param([System.Collections.IDictionary]$Values, [string[]]$Scope = @())
    foreach ($name in $Values.Keys) {
        $value = $Values[$name]
        $path = @($Scope) + $name
        if ($value -is [System.Collections.IDictionary]) {
            Write-VersionScope $value $path
            continue
        }
        $macro = 'WINDOWSAPPSDK_' + (($path -join '_').ToUpperInvariant() -replace '_PACKAGES_', '_PACKAGE_')
        $macro = $macro -replace '_RELEASE_VERSIONTAG$', '_RELEASE_VERSION_TAG'
        $nativeType = 'uint16_t'
        $managedType = 'ushort'
        $literal = [string]$value
        if ($value -is [string]) {
            $nativeType = 'PCWSTR'; $managedType = 'string'; $literal = '"' + $value + '"'
            $header.Add("#define $macro $literal")
            $header.Add("#define ${macro}_W L$literal")
        } else {
            if ($value -is [uint32]) { $nativeType = 'uint32_t'; $managedType = 'uint' }
            if ($value -is [uint64]) { $nativeType = 'uint64_t'; $managedType = 'ulong'; $literal += 'UL' }
            $header.Add("#define $macro $($literal -replace 'UL$', 'ULL')")
        }
        $nativeLiteral = if ($value -is [string]) { "L$literal" } else { $literal -replace 'UL$', 'ULL' }
        $header.Add('#if defined(__cplusplus)')
        $header.Add("namespace Microsoft::WindowsAppSDK::$($Scope -join '::') { constexpr $nativeType $name = $nativeLiteral; }")
        $header.Add('#endif')
        $namespace = 'Microsoft.WindowsAppSDK'
        if ($Scope.Count -gt 1) { $namespace += '.' + ($Scope[0..($Scope.Count - 2)] -join '.') }
        $managed.Add("namespace $namespace { public partial class $($Scope[-1]) { public const $managedType $name = $literal; } }")
    }
}
Write-VersionScope $information
$null = New-Item -ItemType Directory -Path $OutputDirectory -Force
$encoding = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllLines((Join-Path $OutputDirectory 'WindowsAppSDK-VersionInfo.h'), $header, $encoding)
[System.IO.File]::WriteAllLines((Join-Path $OutputDirectory 'WindowsAppSDK-VersionInfo.cs'), $managed, $encoding)
[System.IO.File]::WriteAllText((Join-Path $OutputDirectory 'WindowsAppSDK-VersionInfo.json'),
    ($information | ConvertTo-Json -Depth 8), $encoding)
