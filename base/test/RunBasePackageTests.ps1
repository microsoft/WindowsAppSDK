# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$PackageVersion,
    [string]$PackageDirectory,
    [string]$MsBuildPath,
    [string]$CppWinRTDirectory,
    [string]$FoundationRuntimePath,
    [ValidateSet('Managed', 'Native')][string[]]$ConsumerLanguage = @('Managed', 'Native'),
    [switch]$PolicyOnly
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot\Test-VersionInfo.ps1"
$repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
if (!$PackageDirectory) { $PackageDirectory = Join-Path $repoRoot 'BuildOutput' }
if (!$MsBuildPath) {
    $installation = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -prerelease -requires Microsoft.Component.MSBuild -property installationPath
    $MsBuildPath = Join-Path $installation 'MSBuild\Current\Bin\MSBuild.exe'
}
$run = Join-Path $repoRoot ("BuildOutput\BaseTests\" + [guid]::NewGuid().ToString('N'))
$basePackage = Join-Path $run 'Base'
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::ExtractToDirectory(
    "$PackageDirectory\Microsoft.WindowsAppSDK.Base.$PackageVersion.nupkg", $basePackage)
$foundationPackagePath = "$PackageDirectory\Microsoft.WindowsAppSDK.Foundation.$PackageVersion.nupkg"
$hasFoundation = Test-Path -LiteralPath $foundationPackagePath
$cases = @(
    @{ Name = 'Germanium self-contained'; Arguments = @('/p:WindowsAppSDKSelfContained=true', '/p:ExpectedRegFree=true') },
    @{ Name = 'RS5 framework-dependent'; Arguments = @('/p:TargetPlatformMinVersion=10.0.17763.0', '/p:WindowsAppSDKSelfContained=false', '/p:ExpectedBootstrap=true') },
    @{ Name = 'Germanium explicit bootstrap opt-out'; Arguments = @('/p:WindowsAppSDKSelfContained=false', '/p:WindowsAppSdkBootstrapInitialize=false', '/p:ExpectedBootstrap=false') },
    @{ Name = 'RS5 invalid bootstrap opt-out'; Arguments = @('/p:TargetPlatformMinVersion=10.0.17763.0', '/p:WindowsAppSDKSelfContained=false', '/p:WindowsAppSdkBootstrapInitialize=false'); Error = 'Bootstrapper is required' },
    @{ Name = 'RS5 explicit manual bootstrap'; Arguments = @('/p:TargetPlatformMinVersion=10.0.17763.0', '/p:WindowsAppSDKSelfContained=false', '/p:WindowsAppSDKBootstrapManualInitialize=true', '/p:ExpectedBootstrap=false') },
    @{ Name = '19H1 packaged self-contained'; Arguments = @('/p:TargetPlatformMinVersion=10.0.18362.0', '/p:WindowsPackageType=MSIX', '/p:WindowsAppSDKSelfContained=true', '/p:ExpectedRegFree=true') },
    @{ Name = '19H1 packaged reg-free opt-out'; Arguments = @('/p:TargetPlatformMinVersion=10.0.18362.0', '/p:WindowsPackageType=MSIX', '/p:WindowsAppSDKSelfContained=true', '/p:WindowsAppSdkUndockedRegFreeWinRTInitialize=false', '/p:ExpectedRegFree=false') },
    @{ Name = 'RS5 Base-only reg-free provider'; Arguments = @('/p:TargetPlatformMinVersion=10.0.17763.0', '/p:WindowsPackageType=MSIX', '/p:WindowsAppSDKSelfContained=true', '/p:ExpectedRegFree=true') },
    @{ Name = 'RS5 Base and Foundation reg-free provider'; Arguments = @('/p:TargetPlatformMinVersion=10.0.17763.0', '/p:WindowsPackageType=MSIX', '/p:WindowsAppSDKSelfContained=true', '/p:WithFoundation=true', '/p:ExpectedRegFree=true') },
    @{ Name = 'RS5 invalid reg-free opt-out'; Arguments = @('/p:TargetPlatformMinVersion=10.0.17763.0', '/p:WindowsPackageType=MSIX', '/p:WindowsAppSDKSelfContained=true', '/p:WindowsAppSdkUndockedRegFreeWinRTInitialize=false'); Error = 'Reg-Free WinRT activation is required' },
    @{ Name = 'RS5 packaged deployment provider'; Arguments = @('/p:TargetPlatformMinVersion=10.0.17763.0', '/p:WindowsPackageType=MSIX', '/p:WindowsAppSDKSelfContained=false', '/p:ExpectedDeployment=true') }
)
if (!$hasFoundation) {
    $cases = @($cases | Where-Object { $_.Arguments -notcontains '/p:WithFoundation=true' })
    Write-Output 'SKIP: Base+Foundation integration case requires a matching Foundation component package.'
}
foreach ($language in $ConsumerLanguage) {
    foreach ($case in $cases) {
        $output = & $MsBuildPath "$PSScriptRoot\BasePackagePolicy.proj" /nologo /v:minimal "/p:BasePackageDirectory=$basePackage" "/p:ConsumerLanguage=$language" @($case.Arguments) 2>&1 | Out-String
        $code = $LASTEXITCODE
        if ($case.ContainsKey('Error')) {
            if ($code -eq 0 -or !$output.Contains($case.Error)) { throw "$language $($case.Name): expected diagnostic '$($case.Error)'.`n$output" }
        } elseif ($code -ne 0) { throw "$language $($case.Name) failed.`n$output" }
        Write-Output "PASS: $language $($case.Name)"
    }
}
if ($PolicyOnly) { return }
if (!$CppWinRTDirectory) {
    $version = & $MsBuildPath "$repoRoot\build\RestoreWinAppSDKDependencies.proj" /nologo /getProperty:MicrosoftWindowsCppWinRTVersion
    if ($LASTEXITCODE -ne 0) { throw 'Could not evaluate the CppWinRT tool version.' }
    $CppWinRTDirectory = "$repoRoot\packages\Microsoft.Windows.CppWinRT.$version"
}
$foundationPackage = Join-Path $run 'Foundation'
if ($hasFoundation) {
    [System.IO.Compression.ZipFile]::ExtractToDirectory($foundationPackagePath, $foundationPackage)
}
$projection = Join-Path $run 'projection'
& "$CppWinRTDirectory\bin\cppwinrt.exe" -input sdk "$basePackage\metadata" -base -optimize -output $projection
if ($LASTEXITCODE -ne 0) { throw 'Native Base package projection generation failed.' }
$cache = Join-Path $run 'packages'
$buildCases = $cases + @(
    @{ Name = 'Compatibility enabled'; Arguments = @('/p:WindowsAppSDKSelfContained=true', '/p:WindowsAppSDKRuntimePatchLevel1=2.7.3') },
    @{ Name = 'Default component-only self-contained'; Arguments = @() },
    @{ Name = 'Missing framework-dependent Runtime'; Arguments = @('/p:WindowsAppSDKSelfContained=false', '/p:WindowsAppSdkBootstrapInitialize=false'); Error = 'requires a package reference to Microsoft.WindowsAppSDK.Runtime'; NoRuntime = $true }
)
foreach ($language in $ConsumerLanguage) {
    foreach ($case in $buildCases) {
        $name = $case.Name.Replace(' ', '-')
        $output = Join-Path $run "$language-$name"
        $arguments = @('/nologo', '/v:minimal', '/nr:false', '/p:Configuration=Release', '/p:Platform=x64')
        if ($language -eq 'Managed') {
            $project = "$PSScriptRoot\PackageConsumer\PackageConsumer.csproj"
            $arguments += @('/restore', '/t:Build', "/p:BasePackageVersion=$PackageVersion",
                "/p:RestoreAdditionalProjectSources=$PackageDirectory", "/p:RestoreConfigFile=$repoRoot\NuGet.config",
                "/p:RestorePackagesPath=$cache", "/p:BaseIntermediateOutputPath=$output\obj\", "/p:OutputPath=$output\bin\")
            $arguments += $case.Arguments
        } else {
            $project = "$PSScriptRoot\NativePackageConsumer\NativePackageConsumer.vcxproj"
            $arguments += @("/p:BasePackageDirectory=$basePackage", "/p:FoundationPackageDirectory=$foundationPackage",
                "/p:ProjectionDirectory=$projection", "/p:IntDir=$output\obj\", "/p:OutDir=$output\bin\")
            $arguments += @($case.Arguments | ForEach-Object { $_.Replace('/p:TargetPlatformMinVersion=', '/p:WindowsTargetPlatformMinVersion=') })
        }
        if ($case.Arguments -contains '/p:WindowsAppSDKSelfContained=false' -and !$case.ContainsKey('NoRuntime')) {
            $arguments += "/p:MicrosoftWindowsAppSDKPackageDir=$run\framework-reference\"
        }
        $buildOutput = & $MsBuildPath $project @arguments 2>&1 | Out-String
        $code = $LASTEXITCODE
        $buildOutput | Set-Content -LiteralPath "$output.log"
        if ($case.ContainsKey('Error')) {
            if ($code -eq 0 -or !$buildOutput.Contains($case.Error)) {
                throw "$language $($case.Name): expected diagnostic '$($case.Error)'.`n$buildOutput"
            }
        } else {
            if ($code -ne 0) { throw "$language $($case.Name) compilation failed.`n$buildOutput" }
            $frameworkDependent = $case.Arguments -contains '/p:WindowsAppSDKSelfContained=false'
            $bootstrap = $frameworkDependent -and $case.Arguments -notcontains '/p:WindowsPackageType=MSIX' -and
                ($case.Arguments -notcontains '/p:WindowsAppSdkBootstrapInitialize=false' -or
                 $case.Arguments -contains '/p:WindowsAppSDKBootstrapManualInitialize=true')
            foreach ($file in @('Microsoft.WindowsAppRuntime.Bootstrap.dll', 'Microsoft.WindowsAppRuntime.Bootstrap.Net.dll')) {
                $expected = $bootstrap -and ($language -eq 'Managed' -or $file -notlike '*.Net.dll')
                if ((Test-Path -LiteralPath "$output\bin\$file") -ne $expected) {
                    throw "Incorrect $file output for $language $($case.Name)."
                }
            }
            if ((Test-Path -LiteralPath "$output\bin\Microsoft.WindowsAppRuntime.dll") -eq $frameworkDependent) {
                throw "Incorrect Base runtime output for $language $($case.Name)."
            }
            $withFoundation = $case.Arguments -contains '/p:WithFoundation=true'
            if ((Test-Path -LiteralPath "$output\bin\Microsoft.WindowsAppRuntime.Foundation.dll") -ne $withFoundation) {
                throw "Incorrect Foundation runtime output for $language $($case.Name)."
            }
            foreach ($file in @('DeploymentAgent.exe', 'DynamicDependency.DataStore.exe', 'DynamicDependency.DataStore.ProxyStub.dll',
                    'DynamicDependencyLifetimeManager.exe', 'DynamicDependencyLifetimeManager.ProxyStub.dll',
                    'DynamicDependencyLifetimeManagerShadow.exe', 'PushNotificationsLongRunningTask.exe',
                    'PushNotificationsLongRunningTask.StartupTask.exe')) {
                if (Get-ChildItem -LiteralPath "$output\bin" -Filter $file -Recurse) { throw "Runtime assembly helper leaked into $language $($case.Name): $file" }
            }
            if (!$frameworkDependent -and !$withFoundation -and $case.Arguments -notcontains '/p:WindowsPackageType=MSIX') {
                $runtimeArguments = @()
                if ($case.Arguments -contains '/p:WindowsAppSDKRuntimePatchLevel1=2.7.3') {
                    $runtimeArguments += '--compatibility-initialized'
                }
                & "$output\bin\PackageConsumer.exe" @runtimeArguments
                if ($LASTEXITCODE -ne 0) { throw "$language $($case.Name) runtime test failed." }
            }
        }
        Write-Output "PASS: compiled $language $($case.Name)"
    }
}
if ($ConsumerLanguage -notcontains 'Managed') {
    Write-Output "PASS: compiled native package matrix; artifacts: $run"
    $global:LASTEXITCODE = 0
    return
}
$fixture = Join-Path $PackageDirectory ("BaseTests\payload-" + [guid]::NewGuid().ToString('N'))
foreach ($provider in @('Base', 'Feature')) {
    $folder = Join-Path $fixture "$provider\runtimes-framework\win-x64\native"
    $null = New-Item -ItemType Directory -Path $folder -Force
    [System.IO.File]::WriteAllText("$folder\Microsoft.Internal.FrameworkUdk.dll", $provider)
}
foreach ($selection in @(
        @{ WithFeature = 'false'; FeatureFirst = 'false'; Provider = 'Base' },
        @{ WithFeature = 'true'; FeatureFirst = 'false'; Provider = 'Feature' },
        @{ WithFeature = 'true'; FeatureFirst = 'true'; Provider = 'Feature' })) {
    & $MsBuildPath "$PSScriptRoot\BasePayloadSelection.proj" /nologo /v:minimal "/p:FixtureDirectory=$fixture" `
        "/p:WithFeature=$($selection.WithFeature)" "/p:FeatureFirst=$($selection.FeatureFirst)" "/p:ExpectedProvider=$($selection.Provider)"
    if ($LASTEXITCODE -ne 0) { throw 'Self-contained support ABI payload selection failed.' }
}
Write-Output 'PASS: Base fallback and feature-provided support ABI selection are independent of package ordering'
$project = Join-Path $PSScriptRoot 'BaseOnly\BaseOnly.csproj'
$arguments = @($project, '/restore', '/t:Build', '/nologo', '/v:minimal',
    "/p:BasePackageVersion=$PackageVersion", "/p:RestoreAdditionalProjectSources=$PackageDirectory",
    "/p:RestoreConfigFile=$repoRoot\NuGet.config", "/p:RestorePackagesPath=$cache",
    "/p:BaseIntermediateOutputPath=$run\obj\", "/p:OutputPath=$run\bin\")
& $MsBuildPath @arguments
if ($LASTEXITCODE -ne 0) { throw 'Base-only managed consumer build failed.' }
$assetsPath = Join-Path $run 'obj\project.assets.json'
$assets = Get-Content -LiteralPath $assetsPath -Raw | ConvertFrom-Json
foreach ($library in $assets.libraries.PSObject.Properties.Name) {
    if ($library -match '^Microsoft\.WindowsAppSDK\.(Foundation|InteractiveExperiences)/') {
        throw "Unexpected transitive dependency: $library"
    }
}
foreach ($file in @('Microsoft.WindowsAppRuntime.Bootstrap.dll', 'Microsoft.WindowsAppRuntime.Bootstrap.Net.dll',
        'Microsoft.WindowsAppRuntime.Foundation.dll', 'DeploymentAgent.exe',
        'DynamicDependency.DataStore.exe', 'DynamicDependency.DataStore.ProxyStub.dll',
        'DynamicDependencyLifetimeManager.exe', 'DynamicDependencyLifetimeManager.ProxyStub.dll',
        'DynamicDependencyLifetimeManagerShadow.exe')) {
    if (Get-ChildItem -LiteralPath "$run\bin" -Filter $file -Recurse) { throw "Unexpected Base-only output: $file" }
}
$executable = Get-ChildItem -LiteralPath "$run\bin" -Filter BaseOnly.exe -Recurse | Select-Object -First 1
& $executable.FullName
if ($LASTEXITCODE -ne 0) { throw 'Base-only runtime smoke test failed.' }
foreach ($layout in @(
        @{ Name = 'packaged-framework'; Minimum = '10.0.17763.0'; Packaging = 'MSIX'; Bootstrap = 'false'; Manual = 'false'; Expected = $false },
        @{ Name = 'unpackaged-framework'; Minimum = '10.0.17763.0'; Packaging = 'None'; Bootstrap = 'true'; Manual = 'false'; Expected = $true },
        @{ Name = 'manual-framework'; Minimum = '10.0.17763.0'; Packaging = 'None'; Bootstrap = 'false'; Manual = 'true'; Expected = $true },
        @{ Name = 'germanium-opt-out'; Minimum = '10.0.26100.0'; Packaging = 'None'; Bootstrap = 'false'; Manual = 'false'; Expected = $false })) {
    $output = Join-Path $run $layout.Name
    & $MsBuildPath $project /restore /t:Build /nologo /v:minimal "/p:BasePackageVersion=$PackageVersion" `
        "/p:RestoreAdditionalProjectSources=$PackageDirectory" "/p:RestoreConfigFile=$repoRoot\NuGet.config" `
        "/p:RestorePackagesPath=$cache" "/p:BaseIntermediateOutputPath=$output\obj\" "/p:OutputPath=$output\bin\" `
        /p:WindowsAppSDKSelfContained=false "/p:TargetPlatformMinVersion=$($layout.Minimum)" "/p:WindowsPackageType=$($layout.Packaging)" `
        "/p:WindowsAppSdkBootstrapInitialize=$($layout.Bootstrap)" "/p:WindowsAppSDKBootstrapManualInitialize=$($layout.Manual)" `
        "/p:MicrosoftWindowsAppSDKPackageDir=$run\framework-reference\"
    if ($LASTEXITCODE -ne 0) { throw "Framework-dependent consumer build failed: $($layout.Name)" }
    foreach ($file in @('Microsoft.WindowsAppRuntime.Bootstrap.dll', 'Microsoft.WindowsAppRuntime.Bootstrap.Net.dll')) {
        if ((Test-Path -LiteralPath "$output\bin\$file") -ne $layout.Expected) {
            throw "Incorrect $file output for $($layout.Name)."
        }
    }
    if (Test-Path -LiteralPath "$output\bin\Microsoft.WindowsAppRuntime.dll") {
        throw 'A framework-dependent consumer must not copy the app-local Base runtime.'
    }
    Write-Output "PASS: compiled $($layout.Name) bootstrap payload layout"
}
if ($FoundationRuntimePath) {
    Copy-Item -LiteralPath $FoundationRuntimePath -Destination $executable.DirectoryName
    & $executable.FullName --foundation-compatibility
    if ($LASTEXITCODE -ne 0) { throw 'Legacy Foundation activation compatibility test failed.' }
}
Write-Output "PASS: compiled Base-only package consumer; no Foundation/IXP dependency, no bootstrap binaries; artifacts: $run"
