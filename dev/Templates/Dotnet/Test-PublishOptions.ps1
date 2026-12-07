# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.

[CmdletBinding()]
param(
    [string]$DotnetSdkVersion,
    [string]$TargetFramework,
    [string]$NuGetConfig,
    [string]$OutputDirectory = [System.IO.Path]::GetTempPath(),
    [switch]$KeepWorkingDirectory
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$workingRoot = Join-Path $OutputDirectory ("publish-options-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $workingRoot -Force | Out-Null
$commandIndex = 0

function Invoke-Dotnet {
    param([string[]]$Arguments, [int]$ExpectedExitCode = 0)

    $script:commandIndex++
    $output = & dotnet @Arguments 2>&1
    $exitCode = $LASTEXITCODE
    $text = $output -join [Environment]::NewLine
    $text | Set-Content -LiteralPath (Join-Path $workingRoot "$script:commandIndex.log")
    if ($exitCode -ne $ExpectedExitCode) {
        throw "dotnet $($Arguments -join ' ') failed ($exitCode):`n$text"
    }
    return $text
}

function Assert-Property {
    param($Properties, [string]$Name, [string]$Expected)

    if ($Properties.$Name -ine $Expected) {
        throw "$Name expected '$Expected', got '$($Properties.$Name)'."
    }
}

Push-Location $workingRoot
try {
    if ($DotnetSdkVersion) {
        @{ sdk = @{ version = $DotnetSdkVersion; rollForward = 'disable' } } |
            ConvertTo-Json | Set-Content -LiteralPath 'global.json'
    }
    $sdk = [Version](Invoke-Dotnet @('--version')).Trim()
    $framework = if ($TargetFramework) { $TargetFramework } else { "net$($sdk.Major).0" }
    $optionsPath = Join-Path $workingRoot 'Options.props'
    $templateRoot = Join-Path $PSScriptRoot 'templates'
    $guardPath = Join-Path $workingRoot 'PublishValidation.targets'
    [xml]$validationTemplate = Get-Content -LiteralPath (Join-Path $templateRoot 'blank-app\ProjectTemplate.csproj') -Raw
    $validationTarget = $validationTemplate.SelectSingleNode('/Project/Target[@Name="_ValidateWinAppSdkPublishTooling"]')
    "<Project>$($validationTarget.OuterXml)</Project>" | Set-Content -LiteralPath $guardPath
    $guardedProjects = @(Get-ChildItem -LiteralPath $templateRoot -Filter 'ProjectTemplate.csproj' -Recurse |
        Where-Object { $_.Directory.Name -ne 'class-library' })
    $appProjects = @(Get-ChildItem -LiteralPath $templateRoot -Filter 'ProjectTemplate.csproj' -Recurse |
        Where-Object { $_.Directory.Name -notin @('class-library', 'unit-test') })
    $properties = 'WinAppSdkUseStandardPublishBehavior,PublishAot,PublishTrimmed,PublishReadyToRun,PublishSingleFile,EnableMsixTooling,SelfContained,WindowsAppSDKSelfContained,IncludeAllContentForSelfExtract'
    foreach ($project in $appProjects) {
        foreach ($configuration in @('Debug', 'Release')) {
            foreach ($mode in @('Default', 'Aot', 'SingleFile', 'OptOut', 'DisabledMode')) {
                $options = switch ($mode) {
                    'Aot' { '<PublishAot>true</PublishAot>' }
                    'SingleFile' { '<PublishSingleFile>true</PublishSingleFile>' }
                    'OptOut' { '<PublishTrimmed>false</PublishTrimmed><PublishReadyToRun>false</PublishReadyToRun>' }
                    'DisabledMode' { '<WinAppSdkUseStandardPublishBehavior>false</WinAppSdkUseStandardPublishBehavior>' }
                    default { '' }
                }
                "<Project><PropertyGroup>$options</PropertyGroup></Project>" | Set-Content -LiteralPath $optionsPath
                $arguments = @('msbuild', $project.FullName, '-nologo',
                    "-p:DirectoryBuildPropsPath=$optionsPath", '-p:ImportDirectoryBuildTargets=false',
                    "-p:TargetFramework=$framework-windows10.0.26100.0", '-p:Platform=x64',
                    "-p:Configuration=$configuration", "-getProperty:$properties")
                $state = (Invoke-Dotnet $arguments | ConvertFrom-Json).Properties
                Assert-Property $state 'WinAppSdkUseStandardPublishBehavior' 'true'
                Assert-Property $state 'PublishTrimmed' $(if ($mode -eq 'OptOut') { 'false' } else { 'true' })
                $expectedReadyToRun = switch ($mode) { 'Aot' { '' } 'OptOut' { 'false' } default { 'true' } }
                Assert-Property $state 'PublishReadyToRun' $expectedReadyToRun
                if ($mode -eq 'Aot') {
                    Assert-Property $state 'PublishAot' 'true'
                }
                if ($mode -eq 'SingleFile') {
                    foreach ($name in @('PublishSingleFile', 'EnableMsixTooling', 'SelfContained', 'WindowsAppSDKSelfContained', 'IncludeAllContentForSelfExtract')) {
                        Assert-Property $state $name 'true'
                    }
                }
            }
        }
    }

    $testProject = Join-Path $templateRoot 'unit-test\ProjectTemplate.csproj'
    '<Project />' | Set-Content -LiteralPath $optionsPath
    $state = (Invoke-Dotnet @('msbuild', $testProject, '-nologo', "-p:DirectoryBuildPropsPath=$optionsPath",
        '-p:ImportDirectoryBuildTargets=false', "-p:TargetFramework=$framework-windows10.0.26100.0",
        '-p:Platform=x64', '-getProperty:WinAppSdkUseStandardPublishBehavior,PublishTrimmed,PublishReadyToRun') | ConvertFrom-Json).Properties
    Assert-Property $state 'WinAppSdkUseStandardPublishBehavior' 'true'
    Assert-Property $state 'PublishTrimmed' 'false'
    Assert-Property $state 'PublishReadyToRun' 'true'

    foreach ($project in $guardedProjects) {
        $arguments = @('msbuild', $project.FullName, '-nologo', '-target:_ValidateWinAppSdkPublishTooling',
            "-p:DirectoryBuildPropsPath=$optionsPath", '-p:ImportDirectoryBuildTargets=false',
            "-p:TargetFramework=$framework-windows10.0.26100.0", '-p:Platform=x64')
        $output = Invoke-Dotnet -Arguments $arguments -ExpectedExitCode 1
        if ($output -notmatch 'error WASDKPUB001') {
            throw "$($project.Directory.Name): missing tooling was not rejected."
        }
        Invoke-Dotnet ($arguments + '-p:WinAppSdkStandardPublishBehaviorSupported=true') | Out-Null
        $output = Invoke-Dotnet -Arguments ($arguments + @('-p:WinAppSdkStandardPublishBehaviorSupported=true',
            '-p:WinAppSdkUseStandardPublishBehavior=false')) -ExpectedExitCode 1
        if ($output -notmatch 'error WASDKPUB002') {
            throw "$($project.Directory.Name): global standard-publish opt-out was not rejected."
        }
    }

    # Exercise the actual template property groups against the .NET SDK, independently of WinUI/XAML compilation.
    [xml]$template = Get-Content -LiteralPath (Join-Path $templateRoot 'blank-app\ProjectTemplate.csproj') -Raw
    $publishGroups = ($template.SelectNodes('/Project/PropertyGroup[PublishTrimmed or @Condition]') |
        Where-Object { $_.OuterXml -match 'PublishTrimmed|PublishSingleFile' } |
        ForEach-Object { $_.OuterXml }) -join [Environment]::NewLine
    $probePath = Join-Path $workingRoot 'Probe.csproj'
    @"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>$framework</TargetFramework>
    <RuntimeIdentifier>win-x64</RuntimeIdentifier>
    <SelfContained>true</SelfContained>
    <PublishAot>true</PublishAot>
    <EnableDefaultCompileItems>false</EnableDefaultCompileItems>
  </PropertyGroup>
  <ItemGroup>
    <Compile Include="Program.cs" />
  </ItemGroup>
$publishGroups
</Project>
"@ | Set-Content -LiteralPath $probePath
    @'
using System;
using System.Diagnostics.CodeAnalysis;
using System.Reflection.Emit;
using System.Runtime.CompilerServices;

TrimUnsafe();
if (RuntimeFeature.IsDynamicCodeSupported || RuntimeFeature.IsDynamicCodeCompiled)
    return 1;
try
{
    var dm = new DynamicMethod("Test", typeof(void), []);
    var ilgen = dm.GetILGenerator();
    ilgen.Emit(OpCodes.Ret);
    var d = dm.CreateDelegate<Action>();
    d();
    return 2;
}
catch (PlatformNotSupportedException)
{
    Console.WriteLine("Managed inner loop preserved AOT runtime checks.");
    return 0;
}

[RequiresUnreferencedCode("Publish option regression probe.")]
static void TrimUnsafe() { }
'@ | Set-Content -LiteralPath 'Program.cs'
    foreach ($configuration in @('Debug', 'Release')) {
        $arguments = @('build', $probePath, '-t:Rebuild', '-c', $configuration, '-v:minimal')
        if ($NuGetConfig) {
            $arguments += @('--configfile', $NuGetConfig)
        }
        $output = Invoke-Dotnet $arguments
        foreach ($diagnostic in @('IL2026', 'IL3050')) {
            if ($output -notmatch $diagnostic) {
                throw "Missing $diagnostic in $configuration with unconditional PublishAot."
            }
        }
        $designTime = Invoke-Dotnet @('msbuild', $probePath, '-nologo', '-verbosity:quiet',
            '-target:ResolveLockFileAnalyzers', "-p:Configuration=$configuration",
            '-p:DesignTimeBuild=true', '-p:BuildingInsideVisualStudio=true',
            '-getProperty:PublishAot,EnableAotAnalyzer,EnableTrimAnalyzer', '-getItem:Analyzer') |
            ConvertFrom-Json
        foreach ($name in @('PublishAot', 'EnableAotAnalyzer', 'EnableTrimAnalyzer')) {
            Assert-Property $designTime.Properties $name 'true'
        }
        if (-not ($designTime.Items.Analyzer | Where-Object Identity -Match 'ILLink.*Analyzer')) {
            throw "AOT/trim analyzers were not supplied to the editor in $configuration."
        }
        $assembly = Join-Path $workingRoot "bin\$configuration\$framework\win-x64\Probe.dll"
        $stream = [System.IO.File]::OpenRead($assembly)
        $reader = [System.Reflection.PortableExecutable.PEReader]::new($stream)
        try {
            if ($reader.PEHeaders.CorHeader.ManagedNativeHeaderDirectory.Size -ne 0) {
                throw 'An ordinary build must not native-compile the application.'
            }
        }
        finally {
            $reader.Dispose()
            $stream.Dispose()
        }
        Invoke-Dotnet @($assembly) | Write-Output
    }

    # Isolate synthetic packages from the user's NuGet cache and exercise real transitive restore.
    $feed = Join-Path $workingRoot 'feed'
    $packages = Join-Path $workingRoot 'packages'
    New-Item -ItemType Directory -Path $feed | Out-Null
    $packageDefinitions = @(
        @{ Id = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Version = '1.6.0' },
        @{ Id = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Version = '1.7.10' },
        @{ Id = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Version = '1.7.11' },
        @{ Id = 'Microsoft.WindowsAppSDK.Base'; Version = '88.0.0'; DependencyId = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Dependency = '1.6.0' },
        @{ Id = 'Microsoft.WindowsAppSDK.Base'; Version = '89.0.0'; DependencyId = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Dependency = '1.7.10' },
        @{ Id = 'Microsoft.WindowsAppSDK'; Version = '98.0.0'; DependencyId = 'Microsoft.WindowsAppSDK.Base'; Dependency = '88.0.0' },
        @{ Id = 'Microsoft.WindowsAppSDK'; Version = '99.0.0'; DependencyId = 'Microsoft.WindowsAppSDK.Base'; Dependency = '89.0.0' }
    )
    foreach ($package in $packageDefinitions) {
        $dependency = if ($package['Dependency']) {
            "<dependencies><dependency id=`"$($package.DependencyId)`" version=`"$($package.Dependency)`" /></dependencies>"
        } else { '' }
        $entries = @{
            "$($package.Id).nuspec" = "<package><metadata><id>$($package.Id)</id><version>$($package.Version)</version><authors>Test</authors><description>Publish tooling regression fixture</description>$dependency</metadata></package>"
        }
        if ($package.Id -eq 'Microsoft.Windows.SDK.BuildTools.MSIX' -and $package.Version -ne '1.6.0') {
            $entries["buildTransitive/$($package.Id).targets"] = '<Project><PropertyGroup><WinAppSdkStandardPublishBehaviorSupported>true</WinAppSdkStandardPublishBehaviorSupported></PropertyGroup></Project>'
        }
        $archive = [System.IO.Compression.ZipFile]::Open((Join-Path $feed "$($package.Id).$($package.Version).nupkg"), 'Create')
        try {
            foreach ($entry in $entries.GetEnumerator()) {
                $writer = [System.IO.StreamWriter]::new($archive.CreateEntry($entry.Key).Open())
                try { $writer.Write($entry.Value) } finally { $writer.Dispose() }
            }
        }
        finally { $archive.Dispose() }
    }

    $cases = @(
        @{ Name = 'SdkDependencyFloor' },
        @{ Name = 'NewerDirectOverride'; DirectId = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Direct = '1.7.11'; Resolved = '1.7.11' },
        @{ Name = 'DowngradedMsix'; DirectId = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Direct = '1.6.0'; Downgrade = $true },
        @{ Name = 'DowngradedBase'; DirectId = 'Microsoft.WindowsAppSDK.Base'; Direct = '88.0.0'; Downgrade = $true },
        @{ Name = 'PinnedOlderSdk'; Sdk = '98.0.0'; Resolved = '1.6.0'; Error = 'WASDKPUB001' },
        @{ Name = 'SuppressedMsixDowngrade'; DirectId = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Direct = '1.6.0'; Resolved = '1.6.0'; NoWarn = 'NU1605'; Error = 'WASDKPUB001' },
        @{ Name = 'SuppressedBaseDowngrade'; DirectId = 'Microsoft.WindowsAppSDK.Base'; Direct = '88.0.0'; Resolved = '1.6.0'; NoWarn = 'NU1605'; Error = 'WASDKPUB001' },
        @{ Name = 'MissingTooling'; Sdk = ''; Resolved = ''; Error = 'WASDKPUB001' },
        @{ Name = 'DisabledMode'; StandardBehavior = 'false'; Error = 'WASDKPUB002' },
        @{ Name = 'LateDisabledMode'; LateOverride = '<WinAppSdkUseStandardPublishBehavior>false</WinAppSdkUseStandardPublishBehavior>'; Error = 'WASDKPUB002' },
        @{ Name = 'DesignTimeBeforeRestore'; Sdk = ''; Resolved = ''; DesignTime = 'true' }
    )
    foreach ($case in $cases) {
        $settings = @{
            Sdk = '99.0.0'; DirectId = ''; Direct = ''; Resolved = '1.7.10'; Downgrade = $false
            NoWarn = ''; Error = ''; StandardBehavior = 'true'; LateOverride = ''; DesignTime = 'false'
        }
        foreach ($key in $case.Keys) { $settings[$key] = $case[$key] }
        $caseDirectory = Join-Path $workingRoot $case.Name
        New-Item -ItemType Directory -Path $caseDirectory | Out-Null
        $references = if ($settings.Sdk) { "<PackageReference Include=`"Microsoft.WindowsAppSDK`" Version=`"$($settings.Sdk)`" />" } else { '' }
        if ($settings.Direct) {
            $references += "<PackageReference Include=`"$($settings.DirectId)`" Version=`"$($settings.Direct)`" />"
        }
        $dependencyProject = Join-Path $caseDirectory 'Dependencies.csproj'
        @"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net$($sdk.Major).0</TargetFramework>
    <WinAppSdkUseStandardPublishBehavior>$($settings.StandardBehavior)</WinAppSdkUseStandardPublishBehavior>
    <NoWarn>$($settings.NoWarn)</NoWarn>
    <NuGetAudit>false</NuGetAudit>
  </PropertyGroup>
  <ItemGroup>$references</ItemGroup>
  <Import Project="$guardPath" />
  <PropertyGroup>$($settings.LateOverride)</PropertyGroup>
</Project>
"@ | Set-Content -LiteralPath $dependencyProject
        $arguments = @('restore', $dependencyProject, '--source', $feed, '--packages', $packages, '-v:quiet')
        $expectedExitCode = if ($settings.Downgrade) { 1 } else { 0 }
        $output = Invoke-Dotnet -Arguments $arguments -ExpectedExitCode $expectedExitCode
        if ($settings.Downgrade) {
            if ($output -notmatch 'error NU1605') {
                throw "$($case.Name): restore did not reject the downgrade with NU1605:`n$output"
            }
        }
        else {
            $assets = Get-Content -LiteralPath (Join-Path $caseDirectory 'obj\project.assets.json') -Raw | ConvertFrom-Json
            if ($settings.Resolved -and $assets.libraries.PSObject.Properties.Name -notcontains "Microsoft.Windows.SDK.BuildTools.MSIX/$($settings.Resolved)") {
                throw "$($case.Name): unexpected resolved MSIX version."
            }
            $arguments = @('msbuild', $dependencyProject, '-nologo', '-target:PrepareForBuild',
                "-p:DesignTimeBuild=$($settings.DesignTime)")
            $expectedExitCode = if ($settings.Error) { 1 } else { 0 }
            $output = Invoke-Dotnet -Arguments $arguments -ExpectedExitCode $expectedExitCode
            if ($settings.Error -and $output -notmatch "error $($settings.Error)") {
                throw "$($case.Name): did not reject incompatible publishing settings:`n$output"
            }
        }
    }
    Write-Output "Passed template defaults, required publish mode, tooling downgrade guards, and managed AOT inner-loop checks with SDK $sdk targeting $framework."
}
catch {
    Write-Error -ErrorRecord $_ -ErrorAction Continue
    exit 1
}
finally {
    Pop-Location
    if ($KeepWorkingDirectory) {
        Write-Output "Test artifacts: $workingRoot"
    }
    else {
        Remove-Item -LiteralPath $workingRoot -Recurse -Force
    }
}
exit 0
