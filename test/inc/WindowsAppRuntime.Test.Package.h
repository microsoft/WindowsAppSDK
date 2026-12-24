// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#ifndef __WINDOWSAPPRUNTIME_TEST_PACKAGE_H
#define __WINDOWSAPPRUNTIME_TEST_PACKAGE_H

#include <appmodel.h>

#include <algorithm>
#include <string>
#include <vector>
#include <IsWindowsVersion.h>

#include <WindowsAppRuntime.Test.FileSystem.h>
#include <winrt/Windows.Management.Deployment.h>
#include <winrt/Windows.ApplicationModel.h>
#include <WexTestClass.h>

#define WINDOWSAPPRUNTIME_TEST_METADATA_VERSION            0x0004000107AF014DLLu
#define WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_MAJOR      4
#define WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_MINOR      1
#define WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_BUILD      1967
#define WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_REVISION   333
#define WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_STRING     L"4.1.1967.333"
#define WINDOWSAPPRUNTIME_TEST_METADATA_RELEASE_STRING     L"4"

#define WINDOWSAPPRUNTIME_TEST_MSIX_PUBLISHERID            L"8wekyb3d8bbwe"
#if defined(WINDOWSAPPRUNTIME_DEPLOYMENT_TEST_CUSTOM_PUBLISHER) && defined(WINDOWSAPPRUNTIME_IDENTITY_PUBLISHERID_W)
#define WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID WINDOWSAPPRUNTIME_IDENTITY_PUBLISHERID_W
#else
#define WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID WINDOWSAPPRUNTIME_TEST_MSIX_PUBLISHERID
#endif

#define WINDOWSAPPRUNTIME_TEST_MSIX_FRAMEWORK_PACKAGE_NAME      L"Microsoft.WindowsAppRuntime.4"
#define WINDOWSAPPRUNTIME_TEST_MSIX_DDLM_PACKAGE_NAME           L"WindowsAppRuntime.Test.DDLM"
#define WINDOWSAPPRUNTIME_TEST_MSIX_MAIN_PACKAGE_NAME           L"WindowsAppRuntime.Test.DynDep.DataStore.4"
#define WINDOWSAPPRUNTIME_TEST_MSIX_SINGLETON_PACKAGE_NAME      L"WindowsAppRuntime.Test.Singleton"

#define WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_FRAMEWORK_PACKAGE_NAME L"Microsoft.WindowsAppRuntime.1.0-Test"
#define WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_MAIN_PACKAGE_NAME      L"MicrosoftCorporationII.WinAppRuntime.Main.1.0-T"
#define WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_SINGLETON_PACKAGE_NAME L"MicrosoftCorporationII.WinAppRuntime.Singleton-T"

#define MSIX_PACKAGE_ARCHITECTURE_ARM       L"arm"
#define MSIX_PACKAGE_ARCHITECTURE_ARM64     L"arm64"
#define MSIX_PACKAGE_ARCHITECTURE_NEUTRAL   L"neutral"
#define MSIX_PACKAGE_ARCHITECTURE_X64       L"x64"
#define MSIX_PACKAGE_ARCHITECTURE_X86       L"x86"
#if defined(_M_X64)
#define WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_ARCHITECTURE   MSIX_PACKAGE_ARCHITECTURE_X64
#elif defined(_M_IX86)
#define WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_ARCHITECTURE   MSIX_PACKAGE_ARCHITECTURE_X86
#elif defined(_M_ARM64)
#define WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_ARCHITECTURE   MSIX_PACKAGE_ARCHITECTURE_ARM64
#elif defined(_M_ARM)
#define WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_ARCHITECTURE   MSIX_PACKAGE_ARCHITECTURE_ARM
#else
#   error "Unknown processor architecture"
#endif

#define WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_NAMEPREFIX     L"WindowsAppRuntime.Test.DDLM"
#define WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_VERSION        WINDOWSAPPRUNTIME_TEST_METADATA_VERSION
#define WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_VERSION_STRING WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_STRING
#define WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_NAME           WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_NAMEPREFIX L"." WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_VERSION_STRING L"-" WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_ARCHITECTURE
#define WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_PUBLISHERID    WINDOWSAPPRUNTIME_TEST_MSIX_PUBLISHERID
#define WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_FAMILYNAME     WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_NAME L"_" WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_PUBLISHERID
#define WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_FULLNAME       WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_NAME L"_" WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_VERSION_STRING L"_" WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_ARCHITECTURE L"__" WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_PUBLISHERID

namespace Test::Packages
{
namespace DynamicDependencyLifetimeManager
{
    constexpr PCWSTR c_PackageDirName = L"DynamicDependencyLifetimeManager";
    constexpr PCWSTR c_PackageNamePrefix = WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_NAMEPREFIX;
    constexpr PCWSTR c_PackagePublisherId = WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_PUBLISHERID;
    constexpr PCWSTR c_PackageFamilyName = WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_FAMILYNAME;
    constexpr PCWSTR c_PackageFullName = WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_FULLNAME;
    constexpr const PACKAGE_VERSION GetPackageVersion()
    {
        PACKAGE_VERSION version{};
        version.Major = WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_MAJOR;
        version.Minor = WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_MINOR;
        version.Build = WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_BUILD;
        version.Revision = WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_REVISION;
        return version;
    }
    constexpr const PACKAGE_VERSION c_Version = GetPackageVersion();

    constexpr const UINT32 GetPackageVersionMajorMinor()
    {
        return static_cast<UINT32>((GetPackageVersion().Major << 16) | GetPackageVersion().Minor);
    }
    constexpr const UINT32 c_Version_MajorMinor = GetPackageVersionMajorMinor();
}

namespace WindowsAppRuntimeFramework
{
    constexpr PCWSTR c_PackageDirName = L"Microsoft.WindowsAppRuntime.Framework";
    constexpr PCWSTR c_PackageMsixFilename = L"Microsoft.WindowsAppRuntime.Framework.msix";
    constexpr PCWSTR c_PackageNamePrefix = L"Microsoft.WindowsAppRuntime";
    constexpr PCWSTR c_PackageFamilyName = WINDOWSAPPRUNTIME_TEST_MSIX_FRAMEWORK_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_MSIX_PUBLISHERID;
    constexpr PCWSTR c_PackageFullName = WINDOWSAPPRUNTIME_TEST_MSIX_FRAMEWORK_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_STRING L"_neutral__" WINDOWSAPPRUNTIME_TEST_MSIX_PUBLISHERID;
}

namespace DynamicDependencyDataStore
{
    constexpr PCWSTR c_PackageDirName = L"DynamicDependency.DataStore";
    constexpr PCWSTR c_PackageNamePrefix = L"WindowsAppRuntime.Test.DynDep.DataStore";
    constexpr PCWSTR c_PackageFamilyName = L"WindowsAppRuntime.Test.DynDep.DataStore." WINDOWSAPPRUNTIME_TEST_METADATA_RELEASE_STRING "_" WINDOWSAPPRUNTIME_TEST_MSIX_PUBLISHERID;
    constexpr PCWSTR c_PackageFullName = L"WindowsAppRuntime.Test.DynDep.DataStore." WINDOWSAPPRUNTIME_TEST_METADATA_RELEASE_STRING "_" WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_STRING L"_neutral__" WINDOWSAPPRUNTIME_TEST_MSIX_PUBLISHERID;
}
namespace WindowsAppRuntimeMain = DynamicDependencyDataStore;

namespace WindowsAppRuntimeSingleton
{
    constexpr PCWSTR c_PackageDirName = L"WindowsAppRuntime.Test.Singleton";
    constexpr PCWSTR c_PackageFamilyName = L"WindowsAppRuntime.Test.Singleton_" WINDOWSAPPRUNTIME_TEST_MSIX_PUBLISHERID;
    constexpr PCWSTR c_PackageFullName = L"WindowsAppRuntime.Test.Singleton_" WINDOWSAPPRUNTIME_TEST_PACKAGE_DDLM_VERSION_STRING L"_neutral__" WINDOWSAPPRUNTIME_TEST_MSIX_PUBLISHERID;
}

namespace DeploymentWindowsAppRuntimeFramework
{
    constexpr PCWSTR c_PackageDirName = L"Deployment.WindowsAppRuntime.Test.Framework";
    constexpr PCWSTR c_PackageFamilyName = WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_FRAMEWORK_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
    constexpr PCWSTR c_PackageFullName = WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_FRAMEWORK_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_STRING L"_neutral__" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
}

namespace DeploymentWindowsAppRuntimeRealNameFramework
{
#if defined(WINDOWSAPPRUNTIME_DEPLOYMENT_TEST_CUSTOM_PUBLISHER)
    constexpr PCWSTR c_PackageDirName = L"Deployment.WindowsAppRuntime.Test.RealNameFramework";
#else
    constexpr PCWSTR c_PackageDirName = WindowsAppRuntimeFramework::c_PackageDirName;
#endif
    constexpr PCWSTR c_PackageFamilyName = WINDOWSAPPRUNTIME_TEST_MSIX_FRAMEWORK_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
    constexpr PCWSTR c_PackageFullName = WINDOWSAPPRUNTIME_TEST_MSIX_FRAMEWORK_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_STRING L"_neutral__" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
}

namespace DeploymentWindowsAppRuntimeMain
{
    constexpr PCWSTR c_PackageDirName = L"Deployment.WindowsAppRuntime.Test.Main";
    constexpr PCWSTR c_PackageFamilyName = WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_MAIN_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
    constexpr PCWSTR c_PackageFullName = WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_MAIN_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_STRING L"_neutral__" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
}

namespace DeploymentWindowsAppRuntimeSingleton
{
    constexpr PCWSTR c_PackageDirName = L"Deployment.WindowsAppRuntime.Test.Singleton";
    constexpr PCWSTR c_PackageFamilyName = WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_SINGLETON_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
    constexpr PCWSTR c_PackageFullName = WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_SINGLETON_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_METADATA_VERSION_STRING L"_neutral__" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
}

namespace DeploymentWindowsAppRuntimeSingletonHigherVersion
{
    constexpr PCWSTR c_PackageDirName = L"Deployment.WindowsAppRuntime.Test.SingletonHigherVersion";
    constexpr PCWSTR c_PackageFamilyName = WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_SINGLETON_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
    constexpr PCWSTR c_PackageFullName = WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_SINGLETON_PACKAGE_NAME L"_4.1.1968.333_neutral__" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
}

namespace DeploymentWindowsAppRuntimeSingletonLowerVersion
{
    constexpr PCWSTR c_PackageDirName = L"Deployment.WindowsAppRuntime.Test.SingletonLowerVersion";
    constexpr PCWSTR c_PackageFamilyName = WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_SINGLETON_PACKAGE_NAME L"_" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
    constexpr PCWSTR c_PackageFullName = WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_SINGLETON_PACKAGE_NAME L"_4.1.1966.333_neutral__" WINDOWSAPPRUNTIME_TEST_MSIX_DEPLOYMENT_PUBLISHERID;
}

namespace Details
{
    // Get*PackagePathByFullName() is a two-call API (query the length, then fetch the path), and tests
    // routinely query packages that a previous test (often a separate TAEF process, e.g. with
    // IsolationLevel=Method) just removed. RemovePackageAsync() completes before the OS finishes tearing
    // down the package's machine-wide state, so the package can vanish between the two calls
    // (ERROR_NOT_FOUND from the 2nd call) or report ERROR_KEY_DELETED while its registration is being
    // deleted. Either way the package is going away, which is the same answer the 1st call would have
    // given a moment later, so report it as not found instead of failing the caller's VERIFY (this
    // intermittently failed e.g. Test::Deployment::APITests::ClassInit). Transient in-flux results are
    // retried briefly; anything else still fails.
    inline std::wstring GetPackagePathWithRetry(
        PCWSTR packageFullName,
        decltype(&::GetPackagePathByFullName) getPackagePathByFullName,
        PCWSTR apiName)
    {
        constexpr int c_maxAttempts{ 10 };
        DWORD retryDelayInMilliseconds{ 100 };
        LONG rc{};
        for (int attempt{ 1 }; attempt <= c_maxAttempts; ++attempt)
        {
            UINT32 pathLength{};
            rc = getPackagePathByFullName(packageFullName, &pathLength, nullptr);
            if (rc == ERROR_INSUFFICIENT_BUFFER)
            {
                auto path{ wil::make_process_heap_string(nullptr, pathLength) };
                rc = getPackagePathByFullName(packageFullName, &pathLength, path.get());
                if (rc == ERROR_SUCCESS)
                {
                    return std::wstring{ path.get() };
                }
                if (rc == ERROR_NOT_FOUND)
                {
                    WEX::Logging::Log::Comment(WEX::Common::String().Format(
                        L"%s('%s'): package removed between the length query and the path fetch; treating as not found",
                        apiName, packageFullName));
                }
            }
            if (rc == ERROR_NOT_FOUND)
            {
                return std::wstring{};
            }

            // ERROR_KEY_DELETED = The package's registration is being deleted
            // ERROR_INSUFFICIENT_BUFFER (from the 2nd call) = The path changed between the calls
            const bool isTransient{ (rc == ERROR_KEY_DELETED) || (rc == ERROR_INSUFFICIENT_BUFFER) };
            if (!isTransient || (attempt == c_maxAttempts))
            {
                break;
            }
            WEX::Logging::Log::Comment(WEX::Common::String().Format(
                L"%s('%s') attempt %d/%d returned transient error %ld; retrying in %u ms",
                apiName, packageFullName, attempt, c_maxAttempts, rc, retryDelayInMilliseconds));
            Sleep(retryDelayInMilliseconds);
            retryDelayInMilliseconds = (std::min<DWORD>)(retryDelayInMilliseconds * 2, 1000);
        }
        VERIFY_ARE_EQUAL(ERROR_SUCCESS, rc, WEX::Common::String().Format(L"%s('%s')", apiName, packageFullName));
        return std::wstring{};
    }
}

template <typename T=std::wstring>
inline T GetPackagePath(PCWSTR packageFullName)
{
    return T{ Details::GetPackagePathWithRetry(packageFullName, ::GetPackagePathByFullName, L"GetPackagePathByFullName") };
}

template <typename T=std::wstring>
inline T GetStagedPackagePath(PCWSTR packageFullName)
{
    return T{ Details::GetPackagePathWithRetry(packageFullName, ::GetStagedPackagePathByFullName, L"GetStagedPackagePathByFullName") };
}

#if defined(__APPMODEL_IDENTITY_H)
inline bool IsPackageFamilyRegistered(PCWSTR packageFamilyName, uint64_t minVersion = 0)
{
    winrt::Windows::Management::Deployment::PackageManager packageManager;
    auto packages{ packageManager.FindPackagesForUser(winrt::hstring(), packageFamilyName) };
    for (const winrt::Windows::ApplicationModel::Package& package : packages)
    {
        if (minVersion == 0)
        {
            // Any package in the family is good enough for us
            return true;
        }
        const auto version{ package.Id().Version() };
        const ::AppModel::Identity::PackageVersion packageVersion{ version };
        if (packageVersion >= minVersion)
        {
            return true;
        }
    }
    return false;
}
#endif // defined(__APPMODEL_IDENTITY_H)

#if defined(__APPMODEL_IDENTITY_H)
inline bool IsPackageFamilyRegistered(PCWSTR packageFamilyName, winrt::Windows::ApplicationModel::PackageVersion minVersion)
{
    const ::AppModel::Identity::PackageVersion packageVersion{ minVersion };
    return IsPackageFamilyRegistered(packageFamilyName, packageVersion.Version);
}
#endif // defined(__APPMODEL_IDENTITY_H)

inline std::wstring GetPackagePath(const std::wstring& packageFullName)
{
    return GetPackagePath(packageFullName.c_str());
}

inline bool IsPackageRegistered(PCWSTR packageFullName)
{
    // Check if the package is registered to the current user via GetPackagePath().
    // GetPackagePath() fails if the package isn't registered to the current user.
    // Simplest and most portable test across the platforms we might run on
    const auto path = GetPackagePath(packageFullName);
    return !path.empty();
}

inline bool IsPackageStaged(PCWSTR packageFullName)
{
    // Check if the package is staged
    PackageOrigin packageOrigin{};
    const auto rc{ GetStagedPackageOrigin(packageFullName, &packageOrigin) };
    if (rc == ERROR_SUCCESS)
    {
        return true;
    }
    else if (rc == ERROR_APP_DATA_NOT_FOUND)
    {
        return false;
    }
    THROW_WIN32(rc);
}

inline bool IsPackageAvailable(PCWSTR packageFullName)
{
    // Check if the package is available for use
    // This means registered to the current user OR staged
    // NOTE: To check if a package is staged and not registered to the current user:
    //              bool isStaged = IsPackageAvailable(p) && !IsPackageRegistered(p)
    return IsPackageRegistered(packageFullName) || IsPackageStaged(packageFullName);
}

inline winrt::Windows::ApplicationModel::PackageStatus GetPackageStatus(winrt::Windows::Management::Deployment::PackageManager packageManager, PCWSTR packageFullName)
{
    auto package{ packageManager.FindPackageForUser(winrt::hstring(), packageFullName) };
    return package.Status();
}

inline winrt::Windows::ApplicationModel::PackageStatus GetPackageStatus(PCWSTR packageFullName)
{
    winrt::Windows::Management::Deployment::PackageManager packageManager;
    return GetPackageStatus(packageManager, packageFullName);
}

inline std::filesystem::path GetMsixPackagePath(PCWSTR packageDirName)
{
    // Build the target package's .msix filename. It's under the Solution's $(OutDir)
    // NOTE: It could live in ...\Something.msix\... or ...\Something\...
    auto solutionOutDirPath{ ::Test::FileSystem::GetSolutionOutDirPath() };

    // Filename is packagedirName plus .msix (if not already present)
    std::filesystem::path filename{ packageDirName };
    if (CompareStringOrdinal(filename.extension().c_str(), -1, L".msix", -1, TRUE) != CSTR_EQUAL)
    {
        filename += L".msix";
    }

    // Look in ...\Something.msix\...
    auto msix(solutionOutDirPath);
    msix /= packageDirName;
    msix += L".msix";
    msix /= filename;
    if (!std::filesystem::is_regular_file(msix))
    {
        // Look in ...\Something\...
        msix = solutionOutDirPath;
        msix /= packageDirName;
        msix /= filename;
        WIN32_FILE_ATTRIBUTE_DATA data{};
        const auto ok{ GetFileAttributesExW(msix.c_str(), GetFileExInfoStandard, &data) };
        const auto lastError{ ::GetLastError() };
        if (ok)
        {
            WEX::Logging::Log::Comment(WEX::Common::String().Format(L"GetFileAttributesExW(%ls):TRUE", msix.c_str()));
        }
        else
        {
            WEX::Logging::Log::Comment(WEX::Common::String().Format(L"GetFileAttributesExW(%ls):FALSE LastError:%u", msix.c_str(), lastError));
        }

        std::error_code errorcode{};
        auto isregularfile{ std::filesystem::is_regular_file(msix, errorcode) };
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"std::filesystem::is_regular_file(%ls):%ls error_code:%d %hs", msix.c_str(), isregularfile ? L"True" : L"False", errorcode.value(), errorcode.message().c_str()));

        //VERIFY_IS_TRUE(std::filesystem::is_regular_file(msix));
    }
    return msix.c_str();
}

inline winrt::Windows::Foundation::Uri GetMsixPackageUri(PCWSTR packageDirName)
{
    auto path{ GetMsixPackagePath(packageDirName) };
    return winrt::Windows::Foundation::Uri{ path.c_str() };
}

inline std::filesystem::path GetAppxManifestPackagePath(PCWSTR packageFullName)
{
    auto path{ GetStagedPackagePath<std::filesystem::path>(packageFullName) };
    return path / L"AppxManifest.xml";
}

inline winrt::Windows::Foundation::Uri GetAppxManifestPackageUri(PCWSTR packageFullName)
{
    auto path{ GetAppxManifestPackagePath(packageFullName) };
    return winrt::Windows::Foundation::Uri{ path.c_str() };
}

inline void WaitForPackageEnumerable(PCWSTR packageFullName)
{
    // After AddPackageAsync's async operation completes, the OS-side
    // PackageManager index can lag briefly before the just-registered
    // package becomes visible to family-scoped enumeration AND its on-disk
    // state reports Status.VerifyIsOK(). MddBootstrapInitialize ->
    // PackageDeploymentResolver::Find resolves the DDLM via exactly that
    // path (FindPackagesForUserWithPackageTypes + Status.VerifyIsOK), so a
    // FindPackageForUser-by-full-name poll uses the wrong cache and returns
    // too early. Mirror the resolver's enumeration here so AddPackage only
    // returns once the OS will satisfy MddBootstrapInitialize.
    //
    // PackageFullName format: <Name>_<Version>_<Architecture>_<ResourceId>_<PublisherId>
    // FamilyName format:      <Name>_<PublisherId>  (parts[0] + "_" + parts[4])
    std::wstring fullName{ packageFullName };
    std::vector<std::wstring> parts;
    {
        size_t start{ 0 };
        for (size_t i{ 0 }; i <= fullName.size(); ++i)
        {
            if (i == fullName.size() || fullName[i] == L'_')
            {
                parts.emplace_back(fullName.substr(start, i - start));
                start = i + 1;
            }
        }
    }
    if (parts.size() < 5)
    {
        WEX::Logging::Log::Warning(WEX::Common::String().Format(
            L"WaitForPackageEnumerable('%s'): unparseable full name (parts=%zu); skipping wait",
            packageFullName, parts.size()));
        return;
    }
    const winrt::hstring familyName{ parts[0] + L"_" + parts[4] };
    const winrt::hstring fullNameH{ packageFullName };

    winrt::Windows::Management::Deployment::PackageManager packageManager;
    const auto packageTypes{
        winrt::Windows::Management::Deployment::PackageTypes::Framework |
        winrt::Windows::Management::Deployment::PackageTypes::Main };

    constexpr DWORD c_pollIntervalMs{ 100 };
    constexpr DWORD c_timeoutMs{ 30000 };
    const DWORD startTick{ GetTickCount() };
    for (;;)
    {
        bool found{ false };
        bool statusOk{ false };
        try
        {
            auto packages{ packageManager.FindPackagesForUserWithPackageTypes(winrt::hstring{}, familyName, packageTypes) };
            if (packages)
            {
                for (const auto& candidate : packages)
                {
                    if (candidate.Id().FullName() == fullNameH)
                    {
                        found = true;
                        statusOk = candidate.Status().VerifyIsOK();
                        break;
                    }
                }
            }
        }
        catch (...)
        {
            // PackageManager occasionally throws transient access errors
            // during the index-update window; treat as not-yet-visible.
        }
        if (found && statusOk)
        {
            return;
        }
        const DWORD elapsed{ GetTickCount() - startTick };
        if (elapsed >= c_timeoutMs)
        {
            WEX::Logging::Log::Warning(WEX::Common::String().Format(
                L"WaitForPackageEnumerable('%s', family='%s') timed out after %u ms (found=%d statusOk=%d); downstream bootstrap may race",
                packageFullName, familyName.c_str(), elapsed, found ? 1 : 0, statusOk ? 1 : 0));
            return;
        }
        Sleep(c_pollIntervalMs);
    }
}

inline void AddPackage(PCWSTR packageDirName, PCWSTR packageFullName)
{
    auto msixUri{ GetMsixPackageUri(packageDirName) };

    WEX::Logging::Log::Comment(WEX::Common::String().Format(L"packageManager.AddPackageAsync(): uri=%ls", msixUri.ToString().c_str()));
    winrt::Windows::Management::Deployment::PackageManager packageManager;
    auto options{ winrt::Windows::Management::Deployment::DeploymentOptions::None };

    // AddPackageAsync intermittently fails on the test agents with transient
    // deployment errors (most often 0x80073D02 ERROR_INSTALL_RESOURCES_BUSY)
    // when the previous test's package teardown hasn't fully released file
    // handles. There's no precondition we can poll for here (the deployment
    // service holds an internal lock); the documented mitigation is to back
    // off and reissue. Bounded to 5 attempts so a genuine non-transient
    // failure still surfaces quickly.
    //
    // ERROR_PACKAGES_IN_USE (0x80073D02) specifically means the deployment
    // service found a running process from an earlier-version package in the
    // same family (e.g. a test that activated the app and is still winding
    // down, or a not-yet-completed deferred registration from a prior test)
    // and is refusing to register over it. Backing off and reissuing with
    // the same DeploymentOptions::None can spin through all 5 attempts
    // without ever making progress if that process takes longer than the
    // backoff window to exit and release its package lock. Once we've seen
    // this specific error, switch to
    // DeploymentOptions::ForceTargetApplicationShutdown on the next retry so
    // the deployment service force-closes the blocking process itself
    // instead of us guessing how long to wait; this is the option the
    // platform documents for exactly this error. The first attempt stays
    // non-destructive (DeploymentOptions::None) so a clean install never
    // forcibly terminates anything. This can only ever close a process left
    // over from an earlier, already-finished test - the app a given test is
    // actively exercising is never installed via this helper while it's
    // running. Precedent: Shared.cpp's and TestSetupAndTeardownHelper.h's
    // InstallPackage() helpers already pass ForceApplicationShutdown
    // unconditionally on every install for the same reason; this is scoped
    // to only escalate after a confirmed in-use failure instead.
    winrt::Windows::Management::Deployment::DeploymentResult deploymentResult{ nullptr };
    constexpr int c_maxAttempts{ 5 };
    DWORD backoffMs{ 1000 };
    for (int attempt{ 1 }; attempt <= c_maxAttempts; ++attempt)
    {
        deploymentResult = packageManager.AddPackageAsync(msixUri, nullptr, options).get();
        const HRESULT hr{ deploymentResult.ExtendedErrorCode() };
        if (SUCCEEDED(hr))
        {
            if (attempt > 1)
            {
                WEX::Logging::Log::Comment(WEX::Common::String().Format(
                    L"AddPackageAsync('%s') succeeded on attempt %d", packageFullName, attempt));
            }
            break;
        }
        // Bounded retry on the documented transient install errors.
        const bool isPackageInUse{ hr == HRESULT_FROM_WIN32(ERROR_PACKAGES_IN_USE) };
        const bool isTransient{
            isPackageInUse ||
            hr == HRESULT_FROM_WIN32(ERROR_INSTALL_POLICY_FAILURE) ||
            hr == HRESULT_FROM_WIN32(ERROR_SHARING_VIOLATION) };
        if (!isTransient || attempt == c_maxAttempts)
        {
            break;
        }
        if (isPackageInUse && (options == winrt::Windows::Management::Deployment::DeploymentOptions::None))
        {
            WEX::Logging::Log::Comment(WEX::Common::String().Format(
                L"AddPackageAsync('%s') attempt %d/%d failed with ERROR_PACKAGES_IN_USE; retrying with DeploymentOptions::ForceTargetApplicationShutdown",
                packageFullName, attempt, c_maxAttempts));
            options = winrt::Windows::Management::Deployment::DeploymentOptions::ForceTargetApplicationShutdown;
        }
        WEX::Logging::Log::Comment(WEX::Common::String().Format(
            L"AddPackageAsync('%s') attempt %d/%d failed with transient HRESULT 0x%08X %s; sleeping %u ms before retry",
            packageFullName, attempt, c_maxAttempts, hr, deploymentResult.ErrorText().c_str(), backoffMs));
        Sleep(backoffMs);
        backoffMs = (std::min<DWORD>)(backoffMs * 2, 8000);
    }
    VERIFY_SUCCEEDED(deploymentResult.ExtendedErrorCode(), WEX::Common::String().Format(L"AddPackageAsync('%s') = 0x%0X %s", packageFullName, deploymentResult.ExtendedErrorCode(), deploymentResult.ErrorText().c_str()));

    // Wait for the deployment to be visible to FindPackageForUser before
    // returning so callers (notably MddBootstrapInitialize) don't race the
    // OS package index.
    WaitForPackageEnumerable(packageFullName);
}

inline void AddPackageByUri(
    winrt::Windows::Foundation::Uri packageUri,
    PCWSTR packageFullName,
    bool DeferRegistrationWhenPackagesAreInUse = false,
    PCWSTR externalLocation = nullptr)
{
    // AddPackageByUri added in 20H1
    VERIFY_IS_TRUE(::WindowsVersion::IsWindows10_20H1OrGreater());

    winrt::Windows::Management::Deployment::PackageManager packageManager;
    winrt::Windows::Management::Deployment::AddPackageOptions options;
    options.DeferRegistrationWhenPackagesAreInUse(DeferRegistrationWhenPackagesAreInUse);
    if (externalLocation)
    {
        auto externalLocationUri{ winrt::Windows::Foundation::Uri{ externalLocation } };
        options.ExternalLocationUri(externalLocationUri);
    }
    auto deploymentResult{ packageManager.AddPackageByUriAsync(packageUri, options).get() };
    if (externalLocation)
    {
        VERIFY_SUCCEEDED(deploymentResult.ExtendedErrorCode(),
                         WEX::Common::String().Format(L"AddPackageByUriAsync('%s', ExtLoc='%s') = 0x%0X %s",
                                                      packageFullName, externalLocation ? externalLocation : L"<null>", deploymentResult.ExtendedErrorCode(), deploymentResult.ErrorText().c_str()));
    }
    else
    {
        VERIFY_SUCCEEDED(deploymentResult.ExtendedErrorCode(), WEX::Common::String().Format(L"AddPackageByUriAsync('%s') = 0x%0X %s", packageFullName, deploymentResult.ExtendedErrorCode(), deploymentResult.ErrorText().c_str()));
    }
}

inline void AddPackageByUri(
    PCWSTR packageDirName,
    PCWSTR packageFullName,
    bool DeferRegistrationWhenPackagesAreInUse = false,
    PCWSTR externalLocation = nullptr)
{
    auto msixUri{ GetMsixPackageUri(packageDirName) };
    AddPackageByUri(msixUri, packageFullName, DeferRegistrationWhenPackagesAreInUse, externalLocation);
}

inline void AddPackageDefer(PCWSTR packageDirName, PCWSTR packageFullName, PCWSTR externalLocation = nullptr)
{
    AddPackageByUri(packageDirName, packageFullName, true, externalLocation);
}

inline void AddPackageIfNecessary(PCWSTR packageDirName, PCWSTR packageFullName, PCWSTR externalLocation = nullptr)
{
    if (IsPackageRegistered(packageFullName))
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"AddPackageIfNecessary: %s already registered", packageFullName));
    }
    else
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"AddPackageIfNecessary: %s not registered, adding...", packageFullName));
        if (externalLocation)
        {
            AddPackageByUri(packageDirName, packageFullName, false, externalLocation);
        }
        else
        {
            AddPackage(packageDirName, packageFullName);
        }
    }
}

inline void AddPackageDeferIfNecessary(PCWSTR packageDirName, PCWSTR packageFullName, PCWSTR externalLocation = nullptr)
{
    if (IsPackageRegistered(packageFullName))
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"AddPackageDeferIfNecessary: %s already registered", packageFullName));
    }
    else
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"AddPackageDeferIfNecessary: %s not registered, adding...", packageFullName));
        AddPackageDefer(packageDirName, packageFullName, externalLocation);
    }
}

inline void StagePackage(PCWSTR packageDirName, PCWSTR packageFullName)
{
    auto msixUri{ GetMsixPackageUri(packageDirName) };

    winrt::Windows::Management::Deployment::PackageManager packageManager;
    auto options{ winrt::Windows::Management::Deployment::DeploymentOptions::None };
    auto deploymentResult{ packageManager.StagePackageAsync(msixUri, nullptr, options).get() };
    VERIFY_SUCCEEDED(deploymentResult.ExtendedErrorCode(), WEX::Common::String().Format(L"StagePackageAsync('%s') = 0x%0X %s", packageFullName, deploymentResult.ExtendedErrorCode(), deploymentResult.ErrorText().c_str()));
}

inline void StagePackageByUri(
    winrt::Windows::Foundation::Uri packageUri,
    PCWSTR packageFullName,
    PCWSTR externalLocation = nullptr)
{
    // StagePackageByUri added in 20H1
    VERIFY_IS_TRUE(::WindowsVersion::IsWindows10_20H1OrGreater());

    winrt::Windows::Management::Deployment::PackageManager packageManager;
    winrt::Windows::Management::Deployment::StagePackageOptions options;
    if (externalLocation)
    {
        auto externalLocationUri{ winrt::Windows::Foundation::Uri{ externalLocation } };
        options.ExternalLocationUri(externalLocationUri);
    }
    auto deploymentResult{ packageManager.StagePackageByUriAsync(packageUri, options).get() };
    if (externalLocation)
    {
        VERIFY_SUCCEEDED(deploymentResult.ExtendedErrorCode(),
                         WEX::Common::String().Format(L"StagePackageAsync('%s', ExtLoc='%s') = 0x%0X %s",
                                                      packageFullName, externalLocation, deploymentResult.ExtendedErrorCode(), deploymentResult.ErrorText().c_str()));
    }
    else
    {
        VERIFY_SUCCEEDED(deploymentResult.ExtendedErrorCode(), WEX::Common::String().Format(L"StagePackageAsync('%s') = 0x%0X %s", packageFullName, deploymentResult.ExtendedErrorCode(), deploymentResult.ErrorText().c_str()));
    }
}

inline void StagePackageByUri(
    PCWSTR packageDirName,
    PCWSTR packageFullName,
    PCWSTR externalLocation = nullptr)
{
    auto msixUri{ GetMsixPackageUri(packageDirName) };
    StagePackageByUri(msixUri, packageFullName, externalLocation);
}

inline void StagePackageIfNecessary(PCWSTR packageDirName, PCWSTR packageFullName, PCWSTR externalLocation=nullptr)
{
    if (IsPackageAvailable(packageFullName))
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"StagePackageIfNecessary: %s already staged", packageFullName));
    }
    else
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"StagePackageIfNecessary: %s not staged, staging...", packageFullName));
        if (externalLocation)
        {
            StagePackageByUri(packageDirName, packageFullName, externalLocation);
        }
        else
        {
            StagePackage(packageDirName, packageFullName);
        }
    }
}

inline void RegisterPackage(PCWSTR packageFullName)
{
    winrt::hstring mainPackageFullName{ packageFullName };

    winrt::Windows::Management::Deployment::PackageManager packageManager;
    auto options{ winrt::Windows::Management::Deployment::DeploymentOptions::None };
    auto deploymentResult{ packageManager.RegisterPackageByFullNameAsync(mainPackageFullName, nullptr, options).get() };
    VERIFY_SUCCEEDED(deploymentResult.ExtendedErrorCode(), WEX::Common::String().Format(L"RegisterPackageByFullNameAsync('%s') = 0x%0X %s", packageFullName, deploymentResult.ExtendedErrorCode(), deploymentResult.ErrorText().c_str()));
}

inline void RegisterPackageIfNecessary(PCWSTR packageFullName)
{
    if (IsPackageRegistered(packageFullName))
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"RegisterPackageIfNecessary: %s already registered", packageFullName));
    }
    else
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"RegisterPackageIfNecessary: %s not registered, adding...", packageFullName));
        RegisterPackage(packageFullName);
    }
}

inline void RemovePackage(PCWSTR packageFullName)
{
    winrt::Windows::Management::Deployment::PackageManager packageManager;
    auto deploymentResult{ packageManager.RemovePackageAsync(packageFullName).get() };
    const HRESULT hr{ deploymentResult.ExtendedErrorCode() };
    // Callers use RemovePackage() to ensure a package is absent, frequently on one that isn't
    // installed — so "not installed" is the desired end state, not a failure. Any other
    // non-success (e.g. ERROR_PACKAGES_IN_USE) is a real removal error and must surface, so we
    // don't fall back to the old `if (!deploymentResult)` that silently swallowed everything.
    if (hr == HRESULT_FROM_WIN32(ERROR_INSTALL_PACKAGE_NOT_FOUND))
    {
        return;
    }
    VERIFY_SUCCEEDED(hr, WEX::Common::String().Format(L"RemovePackageAsync('%s') = 0x%0X %s", packageFullName, hr, deploymentResult.ErrorText().c_str()));
}

inline void RemovePackageIfNecessary(PCWSTR packageFullName)
{
    if (IsPackageRegistered(packageFullName))
    {
        RemovePackage(packageFullName);
    }
}

inline bool IsPackageProvisioned(PCWSTR packageFamilyName)
{
    // We have no random access check for a specific package family
    // so we'll have to brute force it by scanning the list of all
    // provisioned packages for the one we're interested in
    winrt::Windows::Management::Deployment::PackageManager packageManager;
    const auto provisionedPackages{ packageManager.FindProvisionedPackages() };
    for (const winrt::Windows::ApplicationModel::Package& provisionedPackage: provisionedPackages)
    {
        if (CompareStringOrdinal(packageFamilyName, -1, provisionedPackage.Id().FamilyName().c_str(), -1, TRUE) == CSTR_EQUAL)
        {
            return true;
        }
    }
    return false;
}

inline void ProvisionPackage(PCWSTR packageFamilyName)
{
    winrt::Windows::Management::Deployment::PackageManager packageManager;
    auto deploymentResult{ packageManager.ProvisionPackageForAllUsersAsync(packageFamilyName).get() };
    VERIFY_SUCCEEDED(deploymentResult.ExtendedErrorCode(), WEX::Common::String().Format(L"ProvisionPackageForAllUsersAsync('%s') = 0x%0X %s", packageFamilyName, deploymentResult.ExtendedErrorCode(), deploymentResult.ErrorText().c_str()));
}

inline void ProvisionPackageIfNecessary(PCWSTR packageFamilyName)
{
    if (IsPackageProvisioned(packageFamilyName))
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"ProvisionPackageIfNecessary: %s already provisioned", packageFamilyName));
    }
    else
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"ProvisionPackageIfNecessary: %s not provisioned, provisioning...", packageFamilyName));
        ProvisionPackage(packageFamilyName);
    }
}

inline void DeprovisionPackage(PCWSTR packageFamilyName)
{
    winrt::Windows::Management::Deployment::PackageManager packageManager;
    auto deploymentResult{ packageManager.DeprovisionPackageForAllUsersAsync(packageFamilyName).get() };
    VERIFY_SUCCEEDED(deploymentResult.ExtendedErrorCode(), WEX::Common::String().Format(L"DeprovisionPackageForAllUsersAsync('%s') = 0x%0X %s", packageFamilyName, deploymentResult.ExtendedErrorCode(), deploymentResult.ErrorText().c_str()));
}

inline void DeprovisionPackageIfNecessary(PCWSTR packageFamilyName)
{
    if (IsPackageProvisioned(packageFamilyName))
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"DeprovisionPackageIfNecessary: %s is provisioned, deprovisioning...", packageFamilyName));
        DeprovisionPackage(packageFamilyName);
    }
    else
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"DeprovisionPackageIfNecessary: %s not provisioned", packageFamilyName));
    }
}

inline void AddPackage_DynamicDependencyLifetimeManager()
{
    AddPackage(Test::Packages::DynamicDependencyLifetimeManager::c_PackageDirName, Test::Packages::DynamicDependencyLifetimeManager::c_PackageFullName);
}

inline void RemovePackage_DynamicDependencyLifetimeManager()
{
    // Best-effort removal. PackageManager.RemovePackage errors if the package
    // is not registered, but if it's not registered we're good. "'Tis the destination
    // that matters, not the journey" so regardless how much or little work
    // we need do, we're happy as long as the package isn't registered when we're done
    //
    // Thus, do a *IfNecessary removal
    RemovePackageIfNecessary(Test::Packages::DynamicDependencyLifetimeManager::c_PackageFullName);
}

inline bool IsPackageRegistered_DynamicDependencyLifetimeManager()
{
    return IsPackageRegistered(Test::Packages::DynamicDependencyLifetimeManager::c_PackageFullName);
}

inline void AddPackage_WindowsAppRuntimeFramework()
{
    AddPackage(Test::Packages::WindowsAppRuntimeFramework::c_PackageDirName, Test::Packages::WindowsAppRuntimeFramework::c_PackageFullName);
}

inline void RemovePackage_WindowsAppRuntimeFramework()
{
    // Best-effort removal. PackageManager.RemovePackage errors if the package
    // is not registered, but if it's not registered we're good. "'Tis the destination
    // that matters, not the journey" so regardless how much or little work
    // we need do, we're happy as long as the package isn't registered when we're done
    //
    // Thus, do a *IfNecessary removal
    RemovePackageIfNecessary(Test::Packages::WindowsAppRuntimeFramework::c_PackageFullName);
}

inline bool IsPackageRegistered_WindowsAppRuntimeFramework()
{
    return IsPackageRegistered(Test::Packages::WindowsAppRuntimeFramework::c_PackageFullName);
}

inline void AddPackage_DynamicDependencyDataStore()
{
    AddPackage(Test::Packages::DynamicDependencyDataStore::c_PackageDirName, Test::Packages::DynamicDependencyDataStore::c_PackageFullName);
}

inline void RemovePackage_DynamicDependencyDataStore()
{
    // Best-effort removal. PackageManager.RemovePackage errors if the package
    // is not registered, but if it's not registered we're good. "'Tis the destination
    // that matters, not the journey" so regardless how much or little work
    // we need do, we're happy as long as the package isn't registered when we're done
    //
    // Thus, do a *IfNecessary removal
    RemovePackageIfNecessary(Test::Packages::DynamicDependencyDataStore::c_PackageFullName);
}

inline bool IsPackageRegistered_DynamicDependencyDataStore()
{
    return IsPackageRegistered(Test::Packages::DynamicDependencyDataStore::c_PackageFullName);
}

inline void AddPackage_WindowsAppRuntimeSingleton()
{
    AddPackage(Test::Packages::WindowsAppRuntimeSingleton::c_PackageDirName, Test::Packages::WindowsAppRuntimeSingleton::c_PackageFullName);
}

inline void RemovePackage_WindowsAppRuntimeSingleton()
{
    // Best-effort removal. PackageManager.RemovePackage errors if the package
    // is not registered, but if it's not registered we're good. "'Tis the destination
    // that matters, not the journey" so regardless how much or little work
    // we need do, we're happy as long as the package isn't registered when we're done
    //
    // Thus, do a *IfNecessary removal
    RemovePackageIfNecessary(Test::Packages::WindowsAppRuntimeSingleton::c_PackageFullName);
}

inline bool IsPackageRegistered_WindowsAppRuntimeSingleton()
{
    return IsPackageRegistered(Test::Packages::WindowsAppRuntimeSingleton::c_PackageFullName);
}

inline void AddPackage_DeploymentWindowsAppRuntimeFramework()
{
    AddPackage(Test::Packages::DeploymentWindowsAppRuntimeFramework::c_PackageDirName, Test::Packages::DeploymentWindowsAppRuntimeFramework::c_PackageFullName);
}

inline void RemovePackage_DeploymentWindowsAppRuntimeFramework()
{
    // Best-effort removal. PackageManager.RemovePackage errors if the package
    // is not registered, but if it's not registered we're good. "'Tis the destination
    // that matters, not the journey" so regardless how much or little work
    // we need do, we're happy as long as the package isn't registered when we're done
    //
    // Thus, do a *IfNecessary removal
    RemovePackageIfNecessary(Test::Packages::DeploymentWindowsAppRuntimeFramework::c_PackageFullName);
}

inline bool IsPackageRegistered_DeploymentWindowsAppRuntimeFramework()
{
    return IsPackageRegistered(Test::Packages::DeploymentWindowsAppRuntimeFramework::c_PackageFullName);
}

inline void AddPackage_DeploymentWindowsAppRuntimeRealNameFramework()
{
    AddPackage(Test::Packages::DeploymentWindowsAppRuntimeRealNameFramework::c_PackageDirName, Test::Packages::DeploymentWindowsAppRuntimeRealNameFramework::c_PackageFullName);
}

inline void RemovePackage_DeploymentWindowsAppRuntimeRealNameFramework()
{
    RemovePackageIfNecessary(Test::Packages::DeploymentWindowsAppRuntimeRealNameFramework::c_PackageFullName);
}

inline void AddPackage_DeploymentWindowsAppRuntimeMain()
{
    AddPackage(Test::Packages::DeploymentWindowsAppRuntimeMain::c_PackageDirName, Test::Packages::DeploymentWindowsAppRuntimeMain::c_PackageFullName);
}

inline void RemovePackage_DeploymentWindowsAppRuntimeMain()
{
    // Best-effort removal. PackageManager.RemovePackage errors if the package
    // is not registered, but if it's not registered we're good. "'Tis the destination
    // that matters, not the journey" so regardless how much or little work
    // we need do, we're happy as long as the package isn't registered when we're done
    //
    // Thus, do a *IfNecessary removal
    RemovePackageIfNecessary(Test::Packages::DeploymentWindowsAppRuntimeMain::c_PackageFullName);
}

inline bool IsPackageRegistered_DeploymentWindowsAppRuntimeMain()
{
    return IsPackageRegistered(Test::Packages::DeploymentWindowsAppRuntimeMain::c_PackageFullName);
}

inline void AddPackage_DeploymentWindowsAppRuntimeSingleton()
{
    AddPackage(Test::Packages::DeploymentWindowsAppRuntimeSingleton::c_PackageDirName, Test::Packages::DeploymentWindowsAppRuntimeSingleton::c_PackageFullName);
}

inline void RemovePackage_DeploymentWindowsAppRuntimeSingleton()
{
    // Best-effort removal. PackageManager.RemovePackage errors if the package
    // is not registered, but if it's not registered we're good. "'Tis the destination
    // that matters, not the journey" so regardless how much or little work
    // we need do, we're happy as long as the package isn't registered when we're done
    //
    // Thus, do a *IfNecessary removal
    RemovePackageIfNecessary(Test::Packages::DeploymentWindowsAppRuntimeSingleton::c_PackageFullName);
}

inline bool IsPackageRegistered_DeploymentWindowsAppRuntimeSingleton()
{
    return IsPackageRegistered(Test::Packages::DeploymentWindowsAppRuntimeSingleton::c_PackageFullName);
}

inline void AddPackage_DeploymentWindowsAppRuntimeSingletonHigherVersion()
{
    AddPackage(Test::Packages::DeploymentWindowsAppRuntimeSingletonHigherVersion::c_PackageDirName, Test::Packages::DeploymentWindowsAppRuntimeSingletonHigherVersion::c_PackageFullName);
}

inline void RemovePackage_DeploymentWindowsAppRuntimeSingletonHigherVersion()
{
    // Best-effort removal. PackageManager.RemovePackage errors if the package
    // is not registered, but if it's not registered we're good. "'Tis the destination
    // that matters, not the journey" so regardless how much or little work
    // we need do, we're happy as long as the package isn't registered when we're done
    //
    // Thus, do a *IfNecessary removal
    RemovePackageIfNecessary(Test::Packages::DeploymentWindowsAppRuntimeSingletonHigherVersion::c_PackageFullName);
}

inline bool IsPackageRegistered_DeploymentWindowsAppRuntimeSingletonHigherVersion()
{
    return IsPackageRegistered(Test::Packages::DeploymentWindowsAppRuntimeSingletonHigherVersion::c_PackageFullName);
}

inline void AddPackage_DeploymentWindowsAppRuntimeSingletonLowerVersion()
{
    AddPackage(Test::Packages::DeploymentWindowsAppRuntimeSingletonLowerVersion::c_PackageDirName, Test::Packages::DeploymentWindowsAppRuntimeSingletonLowerVersion::c_PackageFullName);
}

inline void RemovePackage_DeploymentWindowsAppRuntimeSingletonLowerVersion()
{
    // Best-effort removal. PackageManager.RemovePackage errors if the package
    // is not registered, but if it's not registered we're good. "'Tis the destination
    // that matters, not the journey" so regardless how much or little work
    // we need do, we're happy as long as the package isn't registered when we're done
    //
    // Thus, do a *IfNecessary removal
    RemovePackageIfNecessary(Test::Packages::DeploymentWindowsAppRuntimeSingletonLowerVersion::c_PackageFullName);
}

inline bool IsPackageRegistered_DeploymentWindowsAppRuntimeSingletonLowerVersion()
{
    return IsPackageRegistered(Test::Packages::DeploymentWindowsAppRuntimeSingletonLowerVersion::c_PackageFullName);
}

inline std::filesystem::path GetWindowsAppRuntimeFrameworkMsixPath()
{
    // Determine the location of the WindowsAppRuntime Framework's msix. See GetSolutionOutDirPath() for more details.
    auto path = ::Test::FileSystem::GetSolutionOutDirPath();
    path /= Test::Packages::WindowsAppRuntimeFramework::c_PackageDirName;
    path /= Test::Packages::WindowsAppRuntimeFramework::c_PackageMsixFilename;
    return path;
}

namespace WapProj
{
    inline void AddPackage(std::filesystem::path packagePath, const PCWSTR& packageName, const PCWSTR& packageExtension)
    {
        packagePath /= packageName;
        packagePath += packageExtension;
        auto packagePathUri = winrt::Windows::Foundation::Uri(packagePath.c_str());

        // Install the package
        winrt::Windows::Management::Deployment::PackageManager packageManager;
        auto options{ winrt::Windows::Management::Deployment::DeploymentOptions::None };
        auto deploymentResult{ packageManager.AddPackageAsync(packagePathUri, nullptr, options).get() };
        VERIFY_SUCCEEDED(deploymentResult.ExtendedErrorCode(), WEX::Common::String().Format(L"AddPackageAsync('%s') = 0x%0X %s", packagePath.c_str(), deploymentResult.ExtendedErrorCode(), deploymentResult.ErrorText().c_str()));
    }
}
}
#endif // __WINDOWSAPPRUNTIME_TEST_PACKAGE_H
