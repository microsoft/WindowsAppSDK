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
    $appProjects = @(Get-ChildItem -LiteralPath $templateRoot -Filter 'ProjectTemplate.csproj' -Recurse |
        Where-Object { $_.Directory.Name -notin @('class-library', 'unit-test') })
    $appProjects += Get-Item -LiteralPath (Join-Path $PSScriptRoot '..\Source\ProjectTemplates\Desktop\CSharp\PackagedApp\BlankApp\ProjectTemplate.csproj')
    $properties = 'WinAppSdkUseStandardPublishBehavior,PublishAot,PublishTrimmed,PublishReadyToRun,PublishSingleFile,EnableMsixTooling,SelfContained,WindowsAppSDKSelfContained,IncludeAllContentForSelfExtract'
    foreach ($project in $appProjects) {
        foreach ($configuration in @('Debug', 'Release')) {
            foreach ($mode in @('Default', 'Aot', 'SingleFile', 'OptOut', 'Legacy')) {
                $options = switch ($mode) {
                    'Aot' { '<PublishAot>true</PublishAot>' }
                    'SingleFile' { '<PublishSingleFile>true</PublishSingleFile>' }
                    'OptOut' { '<PublishTrimmed>false</PublishTrimmed><PublishReadyToRun>false</PublishReadyToRun>' }
                    'Legacy' { '<WinAppSdkUseStandardPublishBehavior>false</WinAppSdkUseStandardPublishBehavior>' }
                    default { '' }
                }
                "<Project><PropertyGroup>$options</PropertyGroup></Project>" | Set-Content -LiteralPath $optionsPath
                $arguments = @('msbuild', $project.FullName, '-nologo',
                    "-p:DirectoryBuildPropsPath=$optionsPath", '-p:ImportDirectoryBuildTargets=false',
                    "-p:TargetFramework=$framework-windows10.0.26100.0", '-p:Platform=x64',
                    "-p:Configuration=$configuration", "-getProperty:$properties")
                $state = (Invoke-Dotnet $arguments | ConvertFrom-Json).Properties
                Assert-Property $state 'WinAppSdkUseStandardPublishBehavior' $(if ($mode -eq 'Legacy') { 'false' } else { 'true' })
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
  </PropertyGroup>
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
        @{ Id = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Version = '1.6.0'; Supported = $false },
        @{ Id = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Version = '1.7.10-preview.1'; Supported = $true },
        @{ Id = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Version = '1.7.10'; Supported = $true },
        @{ Id = 'Microsoft.Windows.SDK.BuildTools.MSIX'; Version = '1.7.11'; Supported = $true },
        @{ Id = 'Microsoft.WindowsAppSDK.Base'; Version = '88.0.0'; Dependency = '1.6.0' },
        @{ Id = 'Microsoft.WindowsAppSDK.Base'; Version = '89.0.0'; Dependency = '1.7.10' }
    )
    foreach ($package in $packageDefinitions) {
        $dependency = if ($package['Dependency']) {
            "<dependencies><dependency id=`"Microsoft.Windows.SDK.BuildTools.MSIX`" version=`"$($package.Dependency)`" /></dependencies>"
        } else { '' }
        $entries = @{
            "$($package.Id).nuspec" = "<package><metadata><id>$($package.Id)</id><version>$($package.Version)</version><authors>Test</authors><description>Publish tooling regression fixture</description>$dependency</metadata></package>"
        }
        if ($package.Id -eq 'Microsoft.Windows.SDK.BuildTools.MSIX') {
            $support = if ($package.Supported) { '<PropertyGroup><WinAppSdkStandardPublishBehaviorSupported>true</WinAppSdkStandardPublishBehaviorSupported></PropertyGroup>' } else { '' }
            $entries["buildTransitive/$($package.Id).props"] = "<Project>$support</Project>"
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

    $guard = $template.SelectSingleNode('/Project/Target[@Name="_CheckWinAppSdkPublishTooling"]').OuterXml
    $cases = @(
        @{ Name = 'OldTransitive'; Warning = $true },
        @{ Name = 'NewTransitive'; Base = '89.0.0'; Resolved = '1.7.10' },
        @{ Name = 'NewerDirectOverride'; Direct = '1.7.11'; Resolved = '1.7.11' },
        @{ Name = 'PrereleaseBelowStableMinimum'; Direct = '1.7.10-preview.1'; Resolved = '1.7.10-preview.1'; Warning = $true },
        @{ Name = 'ConfiguredHigherMinimum'; Base = '89.0.0'; Resolved = '1.7.10'; Minimum = '1.8.0'; Warning = $true },
        @{ Name = 'PendingMinimumOldTooling'; Minimum = ''; Warning = $true },
        @{ Name = 'PendingMinimumSupportedTooling'; Minimum = ''; Base = '89.0.0'; Resolved = '1.7.10' },
        @{ Name = 'ExplicitOptOut'; OptIn = 'false'; Warning = $false },
        @{ Name = 'DesignTimeBuild'; DesignTime = 'true'; Warning = $false },
        @{ Name = 'MsixToolingDisabled'; Tooling = 'false'; Warning = $false },
        @{ Name = 'MissingMsix'; Base = ''; Resolved = ''; Warning = $true },
        @{ Name = 'WarningAsError'; Warning = $true; Promote = $true }
    )
    foreach ($case in $cases) {
        $settings = @{ Base = '88.0.0'; Direct = ''; Minimum = '1.7.10'; Resolved = '1.6.0'; OptIn = 'true'; DesignTime = 'false'; Tooling = 'true'; Warning = $false; Promote = $false }
        foreach ($key in $case.Keys) { $settings[$key] = $case[$key] }
        $caseDirectory = Join-Path $workingRoot $case.Name
        New-Item -ItemType Directory -Path $caseDirectory | Out-Null
        $references = if ($settings.Base) { "<PackageReference Include=`"Microsoft.WindowsAppSDK.Base`" Version=`"$($settings.Base)`" />" } else { '' }
        if ($settings.Direct) {
            $references += "<PackageReference Include=`"Microsoft.Windows.SDK.BuildTools.MSIX`" Version=`"$($settings.Direct)`" />"
        }
        $guardProject = Join-Path $caseDirectory 'Guard.csproj'
        @"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net$($sdk.Major).0</TargetFramework>
    <WinAppSdkUseStandardPublishBehavior>$($settings.OptIn)</WinAppSdkUseStandardPublishBehavior>
    <WinAppSdkMinimumMsixBuildToolsVersion>$($settings.Minimum)</WinAppSdkMinimumMsixBuildToolsVersion>
    <EnableMsixTooling>$($settings.Tooling)</EnableMsixTooling>
  </PropertyGroup>
  <ItemGroup>$references</ItemGroup>
  $guard
</Project>
"@ | Set-Content -LiteralPath $guardProject
        Invoke-Dotnet @('restore', $guardProject, '--source', $feed, '--packages', $packages, '-v:quiet') | Out-Null
        $arguments = @('msbuild', $guardProject, '-nologo', '-verbosity:minimal',
            '-target:_CheckWinAppSdkPublishTooling', "-p:DesignTimeBuild=$($settings.DesignTime)",
            "-p:RestorePackagesPath=$packages", '-getProperty:_WinAppSdkResolvedMsixVersion')
        if ($settings.Promote) { $arguments += '-warnAsError:WASDKPUB001' }
        $expectedExitCode = if ($settings.Promote) { 1 } else { 0 }
        $output = Invoke-Dotnet -Arguments $arguments -ExpectedExitCode $expectedExitCode
        if (($output -match 'WASDKPUB001') -ne $settings.Warning) {
            throw "$($case.Name): unexpected tooling diagnostic:`n$output"
        }
        $checked = $settings.OptIn -eq 'true' -and $settings.DesignTime -ne 'true' -and $settings.Tooling -ne 'false'
        if ($checked -and $settings.Resolved -and -not $output.Contains($settings.Resolved)) {
            throw "$($case.Name): did not validate the actually resolved MSIX version."
        }
    }
    Write-Output "Passed template defaults, tooling diagnostics, and managed AOT inner-loop checks with SDK $sdk targeting $framework."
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
