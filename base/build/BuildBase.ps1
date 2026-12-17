# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.
[CmdletBinding()]
param(
    [ValidateSet('all', 'BuildBase', 'StageBaseFiles', 'PackBaseNuget')][string]$Step = 'all',
    [Parameter(Mandatory)][string]$PackageVersion,
    [version]$ReleaseVersion,
    [string]$BinaryVersion = $env:WindowsAppSDKBinaryVersion,
    [version]$RuntimeVersion,
    [string]$Platform = 'x64',
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string]$OutputDirectory,
    [string]$NugetPackageDirectory,
    [string]$MsBuildPath,
    [string]$VersionTag = '',
    [string]$VersionShortTag = '',
    [string]$Channel = 'dev',
    [string]$LicenseFile,
    [string[]]$AdditionalMSBuildArguments = @(),
    [switch]$NoRestore
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
if (!$OutputDirectory) { $OutputDirectory = Join-Path $repoRoot 'BuildOutput' }
if (!$NugetPackageDirectory) { $NugetPackageDirectory = Join-Path $repoRoot 'packages' }
if (!$LicenseFile) { $LicenseFile = Join-Path $repoRoot 'LICENSE' }
$OutputDirectory = [System.IO.Path]::GetFullPath($OutputDirectory)
$NugetPackageDirectory = [System.IO.Path]::GetFullPath($NugetPackageDirectory)
$stage = Join-Path $OutputDirectory 'BaseNuget'
if (!$ReleaseVersion) {
    if ($PackageVersion -notmatch '^(\d+\.\d+\.\d+)(?:[-+]|$)') { throw 'PackageVersion must be a semantic version.' }
    $ReleaseVersion = [version]$Matches[1]
}
if (!$BinaryVersion) { $BinaryVersion = "$($ReleaseVersion.Major + 100).$($ReleaseVersion.Minor).$($ReleaseVersion.Build).0" }
if (!$RuntimeVersion) { $RuntimeVersion = [version]"$($ReleaseVersion.Major).$($ReleaseVersion.Minor).$($ReleaseVersion.Build).$(([version]$BinaryVersion).Revision)" }
if ($VersionTag -and !$VersionShortTag) {
    if ($VersionTag -cmatch '^([a-z.]+)([A-Z0-9]{0,2})$') {
        $VersionShortTag = $VersionTag.Substring(0, 1) + $Matches[2]
    } else { throw 'Supply VersionShortTag for a nonstandard VersionTag.' }
}
if (!$MsBuildPath) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $installation = & $vswhere -latest -prerelease -requires Microsoft.Component.MSBuild -property installationPath
    $MsBuildPath = Join-Path $installation 'MSBuild\Current\Bin\MSBuild.exe'
}
if (!(Test-Path -LiteralPath $MsBuildPath -PathType Leaf)) { throw "MSBuild not found: $MsBuildPath" }
$platforms = @($Platform.Split(',') | ForEach-Object { $_.Trim().ToLowerInvariant() })
foreach ($architecture in $platforms) {
    if ($architecture -notin @('x86', 'x64', 'arm64', 'arm64ec')) { throw "Unsupported platform: $architecture" }
    if ($architecture -eq 'arm64ec' -and $Configuration -ne 'Release') { throw 'ARM64EC requires Release configuration.' }
}

function Invoke-Checked {
    param([string]$Program, [string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed with exit code $LASTEXITCODE." }
}
function Copy-Required {
    param([string]$Source, [string]$Destination)
    if (!(Test-Path -Path $Source)) { throw "Required Base package input is missing: $Source" }
    $null = New-Item -ItemType Directory -Path $Destination -Force
    Copy-Item -Path $Source -Destination $Destination -Recurse -Force
}
$common = @('/nologo', '/v:minimal', "/p:NugetPackageDirectory=$NugetPackageDirectory",
    "/p:RestorePackagesPath=$NugetPackageDirectory", "/p:RestoreConfigFile=$repoRoot\NuGet.config") + $AdditionalMSBuildArguments
$frameworkUdkVersion = & $MsBuildPath "$repoRoot\build\RestoreWinAppSDKDependencies.proj" /nologo `
    /getProperty:MicrosoftWindowsAppSDKBaseFrameworkUdkPackageVersion @common
if ($LASTEXITCODE -ne 0 -or !$frameworkUdkVersion) { throw 'Could not evaluate the Base support ABI version.' }
$frameworkUdkVersion = ($frameworkUdkVersion -join '').Trim()
$common += "/p:MicrosoftFrameworkUdkPackageVersion=$frameworkUdkVersion"
$common += "/p:WindowsAppSDKBaseVersionInfoDirectory=$OutputDirectory\BaseVersionInfo"
$projectionNames = @('Microsoft.Windows.ApplicationModel.DynamicDependency', 'Microsoft.Windows.ApplicationModel.WindowsAppRuntime')

Push-Location $repoRoot
$previousBinaryVersion = $env:WindowsAppSDKBinaryVersion
try {
    if ($Step -in @('all', 'BuildBase')) {
        $env:WindowsAppSDKBinaryVersion = $BinaryVersion
        & "$repoRoot\build\VersionInfo\GenerateVersionInfo.ps1" -ProductMajor $ReleaseVersion.Major -ProductMinor $ReleaseVersion.Minor
        & "$PSScriptRoot\GenerateVersionInfo.ps1" -OutputDirectory "$OutputDirectory\BaseVersionInfo" `
            -ReleaseVersion $ReleaseVersion -RuntimeVersion $RuntimeVersion -Channel $Channel `
            -VersionTag $VersionTag -VersionShortTag $VersionShortTag
        $featureChannel = if ($Channel -eq 'dev') { 'Experimental' } else { $Channel }
        foreach ($feature in @(
                @{ Name = 'DynamicDependency'; Namespace = 'Microsoft.Windows.ApplicationModel.DynamicDependency'; Output = 'TerminalVelocityFeatures-DynamicDependency.h' },
                @{ Name = 'DeploymentAPI'; Namespace = 'Microsoft.Windows.ApplicationModel.WindowsAppRuntime'; Output = 'TerminalVelocityFeatures-DeploymentAPI.h' })) {
            & "$repoRoot\tools\TerminalVelocity\Generate-TerminalVelocityFeatures.ps1" `
                -Path "dev\Common\TerminalVelocityFeatures-$($feature.Name).xml" `
                -Channel $featureChannel -Language C++ -Namespace $feature.Namespace -Output "dev\Common\$($feature.Output)"
        }
        if (!$NoRestore) {
            $configs = @(
                'dev\WindowsAppRuntime_DLL\packages.config',
                'base\dev\WindowsAppRuntime_BootstrapDLL\packages.config',
                'dev\Detours\packages.config',
                'dev\DynamicDependencyDataStore\DynamicDependency.DataStore.ProxyStub\packages.config',
                'dev\DynamicDependencyDataStore\DynamicDependency.DataStore\packages.config',
                'dev\DynamicDependencyLifetimeManager\DynamicDependencyLifetimeManager\packages.config',
                'dev\DynamicDependencyLifetimeManager\DynamicDependencyLifetimeManager.ProxyStub\packages.config',
                'dev\DynamicDependency\DynamicDependencyLifetimeManagerShadow\packages.config',
                'dev\DeploymentAgent\packages.config',
                'dev\PushNotifications\PushNotificationsLongRunningTask.ProxyStub\packages.config',
                'dev\DynamicDependencyLifetimeManager\IDynamicDependencyLifetimeManager\packages.config'
            )
            foreach ($config in $configs) {
                if (Test-Path -LiteralPath $config) {
                    Invoke-Checked 'nuget' @('restore', $config, '-ConfigFile', "$repoRoot\NuGet.config",
                        '-PackagesDirectory', $NugetPackageDirectory, '-NonInteractive')
                }
            }
            Invoke-Checked $MsBuildPath (@('eng\PackageReference\FrameworkUdk\Microsoft.FrameworkUdk.PackageReference.csproj',
                '/t:Restore', '/p:Platform=x64', "/p:Configuration=$Configuration") + $common)
        }
        foreach ($architecture in $platforms) {
            $nativePlatform = if ($architecture -eq 'x86') { 'Win32' } else { $architecture }
            foreach ($project in @('dev\WindowsAppRuntime_DLL\WindowsAppRuntime_BaseDLL.vcxproj',
                    'base\dev\WindowsAppRuntime_BootstrapDLL\WindowsAppRuntime_BootstrapDLL.vcxproj',
                    'dev\DynamicDependencyDataStore\DynamicDependency.DataStore\DynamicDependency.DataStore.vcxproj',
                    'dev\DynamicDependencyLifetimeManager\DynamicDependencyLifetimeManager\DynamicDependencyLifetimeManager.vcxproj',
                    'dev\DynamicDependency\DynamicDependencyLifetimeManagerShadow\DynamicDependencyLifetimeManagerShadow.vcxproj',
                    'dev\DeploymentAgent\DeploymentAgent.vcxproj')) {
                Invoke-Checked $MsBuildPath (@($project, '/t:Build', "/p:Configuration=$Configuration", "/p:Platform=$nativePlatform") + $common)
            }
            $managedPlatform = if ($architecture -eq 'arm64ec') { 'arm64' } else { $architecture }
            foreach ($name in $projectionNames) {
                $project = "dev\Projections\CS\$name\$name.Projection.csproj"
                $target = if ($NoRestore) { '/t:Build' } else { '/restore' }
                Invoke-Checked $MsBuildPath (@($project, $target, "/p:Configuration=$Configuration",
                    "/p:Platform=$managedPlatform", "/p:WindowsAppSDKNativeOutputPlatform=$architecture") + $common)
            }
        }
        $target = if ($NoRestore) { '/t:Build' } else { '/restore' }
        Invoke-Checked $MsBuildPath (@('base\dev\Bootstrap\CS\Microsoft.WindowsAppRuntime.Bootstrap.Net\Microsoft.WindowsAppRuntime.Bootstrap.Net.csproj',
            $target, "/p:Configuration=$Configuration", '/p:Platform=AnyCPU') + $common)
    }
    if ($Step -in @('all', 'StageBaseFiles')) {
        $owner = Join-Path $OutputDirectory 'BaseNuget.owner'
        if (Test-Path -LiteralPath $stage) {
            if (!(Test-Path -LiteralPath $owner) -or (Get-Content -LiteralPath $owner -Raw).Trim() -ne $stage) {
                throw "Refusing to replace unowned staging directory: $stage"
            }
            $resolvedStage = (Resolve-Path -LiteralPath $stage).Path
            Remove-Item -LiteralPath $resolvedStage -Recurse -Force
        }
        Set-Content -LiteralPath $owner -Value $stage -Encoding ascii
        Copy-Required "$PSScriptRoot\NuSpecs\*.targets" "$stage\build"
        Copy-Required "$PSScriptRoot\NuSpecs\Microsoft.WindowsAppSDK.Base.props" "$stage\build"
        Copy-Required "$PSScriptRoot\NuSpecs\Microsoft.WindowsAppSDK.Base.TransportPackage.props" "$stage\build"
        Copy-Required "$PSScriptRoot\NuSpecs\native\*" "$stage\build\native"
        Copy-Required "$PSScriptRoot\NuSpecs\cmake\*" "$stage\build\cmake"
        Copy-Required "$PSScriptRoot\NuSpecs\Microsoft.WindowsAppSDK.Base.Native.props" "$stage\build\native"
        Move-Item -LiteralPath "$stage\build\native\Microsoft.WindowsAppSDK.Base.Native.props" -Destination "$stage\build\native\Microsoft.WindowsAppSDK.Base.props" -Force
        Copy-Required "$PSScriptRoot\NuSpecs\Microsoft.WindowsAppSDK.Base.TransportPackage.props" "$stage\build\native"
        Copy-Required "$PSScriptRoot\NuSpecs\Microsoft.WindowsAppSDK.Base.TransportPackage.targets" "$stage\build\native"
        Copy-Required "$stage\build\*" "$stage\buildTransitive"
        Copy-Required "$repoRoot\base\dev\include\*" "$stage\include"
        Copy-Required "$repoRoot\dev\Common\WindowsAppRuntimeBaseDirectoryAutoInitializer.cs" "$stage\include"
        Copy-Required "$OutputDirectory\BaseVersionInfo\WindowsAppSDK-VersionInfo.*" "$stage\include"
        Copy-Required $LicenseFile $stage
        Copy-Item -LiteralPath $LicenseFile -Destination "$stage\license.txt" -Force
        Copy-Required "$PSScriptRoot\NuSpecs\package.appxfragment" "$stage\runtimes-framework"
        foreach ($architecture in $platforms) {
            $nativeOutput = "$repoRoot\BuildOutput\$Configuration\$architecture"
            foreach ($extension in @('dll', 'pdb')) {
                Copy-Required "$nativeOutput\WindowsAppRuntime_BaseDLL\Microsoft.WindowsAppRuntime.$extension" "$stage\runtimes-framework\win-$architecture\native"
                Copy-Required "$nativeOutput\WindowsAppRuntime_BootstrapDLL\Microsoft.WindowsAppRuntime.Bootstrap.$extension" "$stage\runtimes\win-$architecture\native"
            }
            Copy-Required "$NugetPackageDirectory\Microsoft.FrameworkUdk\$frameworkUdkVersion\runtimes\win10-$architecture\native\Microsoft.Internal.FrameworkUdk.dll" "$stage\runtimes-framework\win-$architecture\native"
            foreach ($helper in @(
                    @{ Name = 'DynamicDependency.DataStore'; Extension = 'exe' },
                    @{ Name = 'DynamicDependency.DataStore.ProxyStub'; Extension = 'dll' },
                    @{ Name = 'DynamicDependencyLifetimeManager'; Extension = 'exe' },
                    @{ Name = 'DynamicDependencyLifetimeManager.ProxyStub'; Extension = 'dll' },
                    @{ Name = 'DynamicDependencyLifetimeManagerShadow'; Extension = 'exe' },
                    @{ Name = 'DeploymentAgent'; Extension = 'exe' })) {
                foreach ($extension in @($helper.Extension, 'pdb')) {
                    Copy-Required "$nativeOutput\$($helper.Name)\$($helper.Name).$extension" "$stage\transport-framework\win-$architecture\$($helper.Name)"
                }
            }
            foreach ($library in @('WindowsAppRuntime_BaseDLL\Microsoft.WindowsAppRuntime.lib',
                    'WindowsAppRuntime_BootstrapDLL\Microsoft.WindowsAppRuntime.Bootstrap.lib')) {
                Copy-Required "$nativeOutput\$library" "$stage\lib\native\$architecture"
            }
            Copy-Required "$nativeOutput\WindowsAppRuntime_BootstrapDLL\MddBootstrap*" "$stage\include"
            foreach ($header in @('MsixDynamicDependency.h', 'wil_msixdynamicdependency.h',
                    'WindowsAppRuntime.SelfContained.h', 'AppModel.Identity.IsPackagedProcess.h')) {
                Copy-Required "$nativeOutput\WindowsAppRuntime_BaseDLL\$header" "$stage\include"
            }
            Copy-Required "$nativeOutput\WindowsAppRuntime_BaseDLL\StrippedWinMD\*.winmd" "$stage\metadata"
            $managedPlatform = if ($architecture -eq 'arm64ec') { 'arm64' } else { $architecture }
            foreach ($name in $projectionNames) {
                Copy-Required "$repoRoot\BuildOutput\$Configuration\$managedPlatform\$name.Projection\$name.Projection.dll" "$stage\lib\net6.0-windows10.0.17763.0"
            }
        }
        Copy-Required "$repoRoot\BuildOutput\$Configuration\AnyCPU\Microsoft.WindowsAppRuntime.Bootstrap.Net\Microsoft.WindowsAppRuntime.Bootstrap.Net.dll" "$stage\lib\net6.0-windows10.0.17763.0"
    }
    if ($Step -in @('all', 'PackBaseNuget')) {
        $versionJson = & $MsBuildPath "$repoRoot\build\RestoreWinAppSDKDependencies.proj" /nologo `
            /getProperty:MicrosoftWindowsSDKBuildToolsVersion,MicrosoftWindowsSDKBuildToolsMSIXVersion,MicrosoftWindowsCppWinRTVersion
        if ($LASTEXITCODE -ne 0) { throw 'Could not evaluate CPM build-tool versions.' }
        $versions = ($versionJson -join "`n" | ConvertFrom-Json).Properties
        [xml]$nuspec = Get-Content -LiteralPath "$PSScriptRoot\NuSpecs\Microsoft.WindowsAppSDK.Base.nuspec" -Raw
        $nuspec.package.metadata.version = $PackageVersion
        foreach ($dependency in $nuspec.SelectNodes("//*[local-name()='dependency']")) {
            $dependency.version = switch ($dependency.id) {
                'Microsoft.Windows.SDK.BuildTools' { $versions.MicrosoftWindowsSDKBuildToolsVersion }
                'Microsoft.Windows.SDK.BuildTools.MSIX' { $versions.MicrosoftWindowsSDKBuildToolsMSIXVersion }
                'Microsoft.Windows.CppWinRT' { $versions.MicrosoftWindowsCppWinRTVersion }
                default { throw "Unrecognized Base dependency: $($dependency.id)" }
            }
        }
        $nuspecPath = Join-Path $OutputDirectory 'Microsoft.WindowsAppSDK.Base.nuspec'
        $nuspec.Save($nuspecPath)
        Invoke-Checked 'nuget' @('pack', $nuspecPath, '-BasePath', $stage, '-OutputDirectory', $OutputDirectory, '-NonInteractive')
        [xml]$transport = Get-Content -LiteralPath "$PSScriptRoot\NuSpecs\Microsoft.WindowsAppSDK.Base.TransportPackage.nuspec" -Raw
        $transport.package.metadata.version = $PackageVersion
        $transportPath = Join-Path $OutputDirectory 'Microsoft.WindowsAppSDK.Base.TransportPackage.nuspec'
        $transport.Save($transportPath)
        Invoke-Checked 'nuget' @('pack', $transportPath, '-BasePath', $stage, '-OutputDirectory', $OutputDirectory, '-NonInteractive')
    }
} finally {
    $env:WindowsAppSDKBinaryVersion = $previousBinaryVersion
    Pop-Location
}
