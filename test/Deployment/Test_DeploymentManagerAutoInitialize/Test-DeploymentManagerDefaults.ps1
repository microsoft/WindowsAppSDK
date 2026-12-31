# Copyright (c) Microsoft Corporation. Licensed under the MIT License.
[CmdletBinding()]
param(
    [string]$NuSpecsPath,
    [string]$MSBuildPath = "MSBuild.exe"
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = "Stop"

if (-not $NuSpecsPath)
{
    $NuSpecsPath = Join-Path $PSScriptRoot "..\..\..\base\build\NuSpecs"
}
$NuSpecsPath = (Resolve-Path -LiteralPath $NuSpecsPath).Path
$temporaryDirectory = Join-Path ([System.IO.Path]::GetTempPath()) ("Deployment Manager Defaults-" + [guid]::NewGuid())
$null = New-Item -ItemType Directory -Path $temporaryDirectory
$passed = 0

try
{
    $header = '<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10" xmlns:uap10="http://schemas.microsoft.com/appx/manifest/uap/windows10/10" xmlns:rescap="http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities">'
    $manifests = @{
        AppContainer = '<Application Id="App" Executable="App.exe" uap10:TrustLevel="appContainer" />'
        Legacy = '<Application Id="App" Executable="App.exe" EntryPoint="Windows.PartialTrustApplication" />'
        WindowsApp = '<Application Id="App" Executable="App.exe" uap10:RuntimeBehavior="windowsApp" />'
        ExplicitFullTrust = '<Application Id="App" Executable="App.exe" EntryPoint="Windows.PartialTrustApplication" uap10:TrustLevel="mediumIL" />'
        FullTrust = '<Application Id="App" Executable="App.exe" uap10:TrustLevel="mediumIL" />'
        Unknown = '<Application Id="App" Executable="App.exe" EntryPoint="$targetentrypoint$" />'
        Mixed = '<Application Id="App" Executable="App.exe" uap10:TrustLevel="appContainer" /><Application Id="Other" Executable="Other.exe" uap10:TrustLevel="mediumIL" />'
    }
    foreach ($name in $manifests.Keys)
    {
        [System.IO.File]::WriteAllText((Join-Path $temporaryDirectory "$name.appxmanifest"),
            "$header<Applications>$($manifests[$name])</Applications><Capabilities /></Package>")
    }
    [System.IO.File]::WriteAllText((Join-Path $temporaryDirectory "Capable.appxmanifest"),
        "$header<Applications>$($manifests.AppContainer)</Applications><Capabilities><rescap:Capability Name=`"packageManagement`" /></Capabilities></Package>")
    [System.IO.File]::WriteAllText((Join-Path $temporaryDirectory "DeclaredFullTrust.appxmanifest"),
        "$header<Applications>$($manifests.AppContainer)</Applications><Capabilities><rescap:Capability Name=`"runFullTrust`" /></Capabilities></Package>")
    [System.IO.File]::WriteAllText((Join-Path $temporaryDirectory "AlternatePrefix.appxmanifest"),
        ("$header<Applications>$($manifests.AppContainer)</Applications><Capabilities><rescap:Capability Name=`"packageManagement`" /></Capabilities></Package>").Replace("rescap:", "restricted:").Replace("xmlns:rescap=", "xmlns:restricted="))

    $cases = @(
        @{ Name = "AppContainer default"; Manifest = "AppContainer"; Expected = "false"; Warning = "disabled" }
        @{ Name = "Legacy AppContainer"; Manifest = "Legacy"; Expected = "false"; Warning = "disabled" }
        @{ Name = "Windows app runtime behavior"; Manifest = "WindowsApp"; Expected = "false"; Warning = "disabled" }
        @{ Name = "Explicit trust overrides entry point"; Manifest = "ExplicitFullTrust"; Expected = "true" }
        @{ Name = "Package management"; Manifest = "Capable"; Expected = "true" }
        @{ Name = "Capability namespace prefix"; Manifest = "AlternatePrefix"; Expected = "true" }
        @{ Name = "Full trust"; Manifest = "FullTrust"; Expected = "true" }
        @{ Name = "Unknown trust"; Manifest = "Unknown"; Expected = "true" }
        @{ Name = "Mixed applications"; Manifest = "Mixed"; Expected = "true" }
        @{ Name = "Full trust capability is not process trust"; Manifest = "DeclaredFullTrust"; Expected = "false"; Warning = "disabled" }
        @{ Name = "Explicit true"; Manifest = "AppContainer"; Expected = "true"; Warning = "explicitly enabled"; Properties = @("WindowsAppSdkDeploymentManagerInitialize=true") }
        @{ Name = "Explicit false"; Manifest = "AppContainer"; Expected = "false"; Properties = @("WindowsAppSdkDeploymentManagerInitialize=false") }
        @{ Name = "Project explicit true"; Manifest = "AppContainer"; Expected = "true"; Warning = "explicitly enabled"; Properties = @("ProjectInitialize=true") }
        @{ Name = "Project explicit false"; Manifest = "AppContainer"; Expected = "false"; Properties = @("ProjectInitialize=false") }
        @{ Name = "Multiple manifests"; Manifest = "AppContainer"; Expected = "true"; SecondManifest = "FullTrust" }
        @{ Name = "ARM64EC initialization"; Manifest = "Capable"; Expected = "true"; Properties = @("Platform=ARM64EC", "WholeProgramOptimization=true") }
        @{ Name = "ARM64EC initialization disabled"; Manifest = "AppContainer"; Expected = "false"; Warning = "disabled"; Properties = @("Platform=ARM64EC", "WholeProgramOptimization=true") }
        @{ Name = "No manifest"; Expected = "true" }
        @{ Name = "Self contained"; Manifest = "AppContainer"; Expected = ""; Properties = @("WindowsAppSDKSelfContained=true") }
        @{ Name = "Unpackaged"; Manifest = "AppContainer"; Expected = ""; Properties = @("WindowsPackageType=None") }
        @{ Name = "Library"; Manifest = "AppContainer"; Expected = ""; Properties = @("OutputType=Library") }
        @{ Name = "Design time"; Manifest = "AppContainer"; Expected = "true"; Properties = @("DesignTimeBuild=true") }
        @{ Name = "Packaging partial override"; Manifest = "FullTrust"; Child = "FullTrust"; Packaging = "Partial"; Expected = "false"; Warning = "disabled" }
        @{ Name = "Packaging full override"; Manifest = "AppContainer"; Child = "AppContainer"; Packaging = "Full"; Expected = "true" }
        @{ Name = "Packaging default full"; Manifest = "AppContainer"; Child = "AppContainer"; Packaging = ""; Expected = "true" }
        @{ Name = "Packaging capabilities override child"; Manifest = "Capable"; Child = "AppContainer"; Packaging = "Partial"; Expected = "true" }
    )

    foreach ($language in @("Managed", "Native"))
    {
        foreach ($case in $cases)
        {
            $project = Join-Path $PSScriptRoot "DeploymentManagerDefaults.proj"
            $expectedMacro = ([string]($case.Expected -eq "true")).ToLowerInvariant()
            $arguments = @("/nologo", "/v:minimal", "/nr:false", "/p:NuSpecsPath=$NuSpecsPath",
                "/p:TestLanguage=$language", "/p:ExpectedInitialize=$($case.Expected)",
                "/p:ExpectedMacro=$expectedMacro")
            if ($case.ContainsKey("Manifest"))
            {
                $arguments += "/p:TestManifest=$(Join-Path $temporaryDirectory ($case.Manifest + '.appxmanifest'))"
            }
            if ($case.ContainsKey("Properties"))
            {
                $arguments += @($case.Properties | ForEach-Object { "/p:$_" })
            }
            if ($case.ContainsKey("SecondManifest"))
            {
                $arguments += "/p:SecondManifest=$(Join-Path $temporaryDirectory ($case.SecondManifest + '.appxmanifest'))"
            }
            if ($case.ContainsKey("Packaging"))
            {
                $project = Join-Path $PSScriptRoot "DeploymentManagerPackaging.wapproj"
                $arguments += "/p:PackagingTrustLevel=$($case.Packaging)"
                $arguments += "/p:ChildManifest=$(Join-Path $temporaryDirectory ($case.Child + '.appxmanifest'))"
            }
            $output = @(& $MSBuildPath $project @arguments 2>&1)
            if ($LASTEXITCODE -ne 0)
            {
                throw "$language / $($case.Name) failed:`n$($output -join "`n")"
            }
            $warnings = @($output | Where-Object { "$_" -match "warning WASDK1010:" })
            if ($case.ContainsKey("Warning"))
            {
                if ($warnings.Count -ne 1 -or "$($warnings[0])" -notmatch $case.Warning)
                {
                    throw "$language / $($case.Name): expected one '$($case.Warning)' diagnostic, got:`n$($output -join "`n")"
                }
            }
            elseif ($warnings.Count -ne 0)
            {
                throw "$language / $($case.Name): unexpected diagnostic:`n$($output -join "`n")"
            }
            $passed++
            Write-Host "PASS: $language / $($case.Name)"
        }
    }
    Write-Host "$passed deployment initialization tests passed."
}
finally
{
    # This directory contains only manifests created by this invocation.
    Remove-Item -LiteralPath $temporaryDirectory -Recurse -Force
}
exit 0
