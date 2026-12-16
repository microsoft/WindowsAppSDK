# Copyright (c) Microsoft Corporation and Contributors.
# Licensed under the MIT License.

[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$temporaryRoot = Join-Path ([IO.Path]::GetTempPath()) "WinAppSDK-Publisher-$([guid]::NewGuid().ToString('N'))"
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$visualStudio = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $visualStudio) { throw 'Visual Studio C++ build tools are required.' }
$msbuild = Join-Path $visualStudio 'MSBuild\Current\Bin\MSBuild.exe'
$toolset = Get-ChildItem -Path (Join-Path $visualStudio 'MSBuild\Microsoft\VC\*\Platforms\x64\PlatformToolsets\v*') -Directory |
    Where-Object { $_.Name -match '^v\d+$' } |
    Sort-Object Name -Descending |
    Select-Object -First 1 -ExpandProperty Name
if (-not $toolset) { throw 'No installed native C++ platform toolset was found.' }
$bootstrap = [IO.File]::ReadAllText((Join-Path $root 'dev\WindowsAppRuntime_BootstrapDLL\MddBootstrap.cpp'))
$publisherFunction = [regex]::Match($bootstrap, '(?ms)^static PCWSTR GetExpectedPublisherId\(\)\s*\{.*?^\}').Value
$familyFunction = [regex]::Match($bootstrap, '(?ms)^std::wstring GetFrameworkPackageFamilyName\(\s*UINT32 majorMinorVersion,\s*PCWSTR versionTag\)\s*\{.*?^\}').Value
if (-not $publisherFunction -or -not $familyFunction) { throw 'Cannot locate the runtime discovery functions.' }
$deployment = [IO.File]::ReadAllText((Join-Path $root 'dev\Deployment\DeploymentManager.cpp'))
$deploymentPublisherFunction = [regex]::Match($deployment, '(?ms)^    static std::wstring GetExpectedPublisherId\(\)\s*\{.*?^    \}').Value
$deploymentTestInitFunction = [regex]::Match($deployment, '(?ms)^STDAPI DeploymentManagerTestInitialize\(.*?^CATCH_RETURN\(\)').Value
if (-not $deploymentPublisherFunction -or -not $deploymentTestInitFunction) { throw 'Cannot locate the deployment publisher test-override functions.' }
[xml]$props = Get-Content -LiteralPath (Join-Path $root 'Directory.Build.props') -Raw
$publisherProperty = @($props.Project.ItemDefinitionGroup | Where-Object {
    $_.GetAttribute('Condition') -eq "'`$(WindowsAppSDKRuntimePublisherId)' != ''"
})
if ($publisherProperty.Count -ne 1) { throw 'Cannot locate the runtime publisher build property.' }
$publisherPropertyXml = $publisherProperty[0].OuterXml.Replace(' xmlns="http://schemas.microsoft.com/developer/msbuild/2003"', '')

try {
    New-Item -ItemType Directory -Path $temporaryRoot | Out-Null
    @"
#include <windows.h>
#include <appmodel.h>
#include <cstdint>
#include <format>
#include <stdexcept>
#include <string>
#include <PackageDefinitions.h>
#define THROW_HR_IF_MSG(hr, condition, ...) if (condition) throw std::runtime_error("package family too long")
#define CATCH_RETURN() catch (...) { return E_FAIL; }
namespace wil { struct srwlock { int lock_shared() { return 0; } int lock_exclusive() { return 0; } }; }
namespace winrt::Microsoft::Windows::ApplicationModel::WindowsAppRuntime::implementation
{
    static std::wstring s_testPackagePublisherId;
    static wil::srwlock s_testPackagePublisherIdLock;
$deploymentPublisherFunction
}
$deploymentTestInitFunction
static std::wstring g_test_ddlmPackagePublisherId;
static std::wstring g_test_frameworkPackageNamePrefix;
$publisherFunction
$familyFunction
int wmain(int argc, wchar_t** argv)
{
    if (argc != 2) return 1;
    const std::wstring expected{argv[1]};
    if (WINDOWSAPPRUNTIME_PACKAGE_PUBLISHERID != expected) return 2;
    if (WINDOWSAPPRUNTIME_PACKAGE_NAME_SUFFIX != L"_" + expected) return 3;
    if (winrt::Microsoft::Windows::ApplicationModel::WindowsAppRuntime::implementation::GetExpectedPublisherId() != expected) return 8;
    if (FAILED(DeploymentManagerTestInitialize(L"8wekyb3d8bbwe"))) return 9;
    if (winrt::Microsoft::Windows::ApplicationModel::WindowsAppRuntime::implementation::GetExpectedPublisherId() != L"8wekyb3d8bbwe") return 10;
    if (FAILED(DeploymentManagerTestInitialize(nullptr))) return 11;
    if (winrt::Microsoft::Windows::ApplicationModel::WindowsAppRuntime::implementation::GetExpectedPublisherId() != expected) return 12;
    if (GetFrameworkPackageFamilyName(0x00020000, nullptr) != L"Microsoft.WindowsAppRuntime.2_" + expected) return 4;
    if (GetFrameworkPackageFamilyName(0x00020000, L"preview1") != L"Microsoft.WindowsAppRuntime.2-preview1_" + expected) return 5;
    if (GetFrameworkPackageFamilyName(0x00010008, L"preview1") != L"Microsoft.WindowsAppRuntime.1.8-preview1_" + expected) return 6;
    g_test_frameworkPackageNamePrefix = L"Contoso.Runtime";
    g_test_ddlmPackagePublisherId = L"testpublisher1";
    if (GetFrameworkPackageFamilyName(0x00020000, nullptr) != L"Contoso.Runtime.2_testpublisher1") return 7;
    return 0;
}
"@ | Set-Content -LiteralPath (Join-Path $temporaryRoot 'test.cpp') -Encoding UTF8
    $includes = [Security.SecurityElement]::Escape("$root\dev\Common;$root\dev\Deployment")
    $source = [Security.SecurityElement]::Escape((Join-Path $temporaryRoot 'test.cpp'))
    @"
<Project DefaultTargets="Build" xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
  <ItemGroup Label="ProjectConfigurations"><ProjectConfiguration Include="Release|x64"><Configuration>Release</Configuration><Platform>x64</Platform></ProjectConfiguration></ItemGroup>
  <PropertyGroup>
    <ImportDirectoryBuildProps>false</ImportDirectoryBuildProps>
    <ImportDirectoryBuildTargets>false</ImportDirectoryBuildTargets>
    <Configuration>Release</Configuration><Platform>x64</Platform>
  </PropertyGroup>
  <Import Project="`$(VCTargetsPath)\Microsoft.Cpp.Default.props" />
  <PropertyGroup Label="Configuration"><ConfigurationType>Application</ConfigurationType><UseDebugLibraries>false</UseDebugLibraries><PlatformToolset>$toolset</PlatformToolset><WindowsTargetPlatformVersion>10.0</WindowsTargetPlatformVersion></PropertyGroup>
  <Import Project="`$(VCTargetsPath)\Microsoft.Cpp.props" />
  <PropertyGroup><OutDir>`$(MSBuildProjectDirectory)\out\</OutDir><IntDir>`$(MSBuildProjectDirectory)\obj\</IntDir></PropertyGroup>
  <ItemDefinitionGroup><ClCompile><LanguageStandard>stdcpp20</LanguageStandard><ExceptionHandling>Sync</ExceptionHandling><AdditionalIncludeDirectories>$includes</AdditionalIncludeDirectories></ClCompile></ItemDefinitionGroup>
  $publisherPropertyXml
  <ItemGroup><ClCompile Include="$source" /></ItemGroup>
  <Import Project="`$(VCTargetsPath)\Microsoft.Cpp.targets" />
</Project>
"@ | Set-Content -LiteralPath (Join-Path $temporaryRoot 'identity.vcxproj') -Encoding UTF8
    foreach ($case in @(
        @{ Name = 'default'; Property = ''; Expected = '8wekyb3d8bbwe' },
        @{ Name = 'production'; Property = '8wekyb3d8bbwe'; Expected = '8wekyb3d8bbwe' },
        @{ Name = 'test'; Property = '125rzkzqaqjwj'; Expected = '125rzkzqaqjwj' }
    )) {
        & $msbuild (Join-Path $temporaryRoot 'identity.vcxproj') /t:Rebuild /nologo /v:minimal "/p:WindowsAppSDKRuntimePublisherId=$($case.Property)"
        if ($LASTEXITCODE -ne 0) { throw "$($case.Name) identity compilation failed." }
        & (Join-Path $temporaryRoot 'out\identity.exe') $case.Expected
        if ($LASTEXITCODE -ne 0) { throw "$($case.Name) identity discovery failed: $LASTEXITCODE" }
        Write-Host "PASS: $($case.Name) deployment identity, bootstrap discovery and explicit test overrides."
    }
}
finally {
    if (Test-Path -LiteralPath $temporaryRoot) {
        Remove-Item -LiteralPath $temporaryRoot -Recurse -Force
    }
}
