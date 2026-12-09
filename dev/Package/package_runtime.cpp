// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#include "pch.h"

#include "package_runtime.h"

#include "PackageTelemetry.h"

#include "PackageContainment.h"

namespace appmodel
{
static bool IsPathSupported_Mutable()
{
    // Cache the answer on first query
    static bool s_isSupported{ !!::WindowsAppRuntime_IsPackageFeatureSupported(PackageFeature_PackagePath_Mutable) };
    return s_isSupported;
}

static bool IsPathSupported_ExternalLocation()
{
    // Cache the answer on first query
    static bool s_isSupported{ !!::WindowsAppRuntime_IsPackageFeatureSupported(PackageFeature_PackagePath_ExternalLocation) };
    return s_isSupported;
}

inline GetPackageFilePathOptions package_properties_to_options(
    std::uint32_t packageInfoFlags)
{
    const auto hostRuntimeMatch{ WI_IsFlagSet(packageInfoFlags, PACKAGE_PROPERTY_HOSTRUNTIME) ?
                                   GetPackageFilePathOptions_SearchHostRuntimeDependencies :
                                   GetPackageFilePathOptions_None };
    if (WI_IsFlagSet(packageInfoFlags, PACKAGE_PROPERTY_FRAMEWORK))
    {
        return GetPackageFilePathOptions_SearchFrameworkPackages | hostRuntimeMatch;
    }
    else if (WI_IsFlagSet(packageInfoFlags, PACKAGE_PROPERTY_OPTIONAL))
    {
        return GetPackageFilePathOptions_SearchOptionalPackages | hostRuntimeMatch;
    }
    else if (WI_IsFlagSet(packageInfoFlags, PACKAGE_PROPERTY_RESOURCE))
    {
        return GetPackageFilePathOptions_SearchResourcePackages | hostRuntimeMatch;
    }
    else if (WI_IsFlagSet(packageInfoFlags, PACKAGE_PROPERTY_BUNDLE))
    {
        return GetPackageFilePathOptions_SearchBundlePackages | hostRuntimeMatch;
    }
    else
    {
        // PACKAGE_INFO.flags has no PACKAGE_PROPERTY_MAIN so we can only determine PackageType=Main
        // by first verifying it's not any other type of package (Bundle|Framework|Optional|Resource).
        // When all else is ruled out what we're left with must be a Main package
        return GetPackageFilePathOptions_SearchMainPackages | hostRuntimeMatch;
    }
}

inline GetPackageFilePathOptions get_package_properties(
    PCWSTR packageFullName,
    PACKAGE_INFO_REFERENCE packageInfoReference)
{
    // Fetch the package's properties
    constexpr auto flags{ PACKAGE_FILTER_BUNDLE | PACKAGE_FILTER_HEAD | PACKAGE_FILTER_DIRECT | PACKAGE_FILTER_RESOURCE | PACKAGE_FILTER_OPTIONAL | PACKAGE_FILTER_HOSTRUNTIME | PACKAGE_FILTER_STATIC | PACKAGE_FILTER_DYNAMIC | PACKAGE_INFORMATION_BASIC };
    std::uint32_t bufferLength{};
    std::uint32_t count{};
    auto rc{ ::GetPackageInfo(packageInfoReference, flags, &bufferLength, nullptr, &count) };
    if (rc != ERROR_INSUFFICIENT_BUFFER)
    {
        if (rc == ERROR_SUCCESS)
        {
            if (count == 0)
            {
                // Package not found
                return GetPackageFilePathOptions_None;
            }
            THROW_HR(E_UNEXPECTED); // This should never occur
        }
        THROW_WIN32_MSG(rc, "GetPackageInfo(...query...) %ls", packageFullName);
    }
    std::unique_ptr<BYTE[]> buffer{ std::make_unique<BYTE[]>(bufferLength) };
    THROW_IF_WIN32_ERROR_MSG(::GetPackageInfo(packageInfoReference, flags, &bufferLength, buffer.get(), &count),
                             "GetPackageInfo: %ls", packageFullName);
    THROW_HR_IF(E_UNEXPECTED, count == 0);  // This should never occur
    const auto& packageInfo{ *reinterpret_cast<PACKAGE_INFO*>(buffer.get()) };

    // Convert the package properties to options
    return package_properties_to_options(packageInfo.flags);
}

inline bool is_match_for_package_properties(
    PCWSTR packageFullName,
    _In_ GetPackageFilePathOptions options,
    PACKAGE_INFO_REFERENCE packageInfoReference)
{
    // Detect PackageType|HostRuntimeDependency
    //
    // If options = All or None specified then all packages are a match thus no need to fetch the package's properties
    constexpr auto maskMatchPackageType{ GetPackageFilePathOptions_SearchMainPackages |
                                         GetPackageFilePathOptions_SearchFrameworkPackages |
                                         GetPackageFilePathOptions_SearchOptionalPackages |
                                         GetPackageFilePathOptions_SearchResourcePackages |
                                         GetPackageFilePathOptions_SearchBundlePackages |
                                         GetPackageFilePathOptions_SearchHostRuntimeDependencies };
    const auto optionsToMatch{ options & maskMatchPackageType };
    if ((optionsToMatch == GetPackageFilePathOptions_None) || (optionsToMatch == maskMatchPackageType))
    {
        return true;
    }

    // Fetch the package's properties
    const auto packageProperties{ get_package_properties(packageFullName, packageInfoReference) };

    // Does this package meet the criteria?
    return WI_IsAnyFlagSet(packageProperties, optionsToMatch);
}

inline bool is_match_for_package_properties(
    _In_ GetPackageFilePathOptions options,
    GetPackageFilePathOptions packagePathOptions)
{
    // Detect PackageType|HostRuntimeDependency
    //
    // If options = All or None specified then all packages are a match thus no need to fetch the package's properties
    constexpr auto maskMatchPackageType{ GetPackageFilePathOptions_SearchMainPackages |
                                         GetPackageFilePathOptions_SearchFrameworkPackages |
                                         GetPackageFilePathOptions_SearchOptionalPackages |
                                         GetPackageFilePathOptions_SearchResourcePackages |
                                         GetPackageFilePathOptions_SearchBundlePackages |
                                         GetPackageFilePathOptions_SearchHostRuntimeDependencies };
    constexpr auto maskMatchAll{ maskMatchPackageType };
    const auto optionsToMatch{ options & maskMatchAll };
    if ((optionsToMatch == GetPackageFilePathOptions_None) || (optionsToMatch == maskMatchAll))
    {
        return true;
    }

    // Does this package meet the criteria?
    return WI_IsAnyFlagSet(packagePathOptions, optionsToMatch);
}

inline std::filesystem::path get_package_file_for_location(
    PCWSTR packageFullName,
    _In_ PCWSTR filename,
    PackagePathType packagePathType)
{
    // Availability is a matter of timeline:
    //   * PackagePathType_Install is available since Win8
    //   * PackagePathType_Mutable is available since 19H1
    //   * PackagePathType_Effective is available since 19H1
    //   * PackagePathType_MachineExternal is available since 20H1
    //   * PackagePathType_UserExternal is available since 20H1
    //   * PackagePathType_EffectiveExternal is available since 20H1
    // GetPackagePathByFullName() is available since Win8
    // GetPackagePathByFullName2() is available since 19H1 (though not all PackagePathType values were supported that early)
    //
    // Treat asks for locations not supported by the current system the same as not-found
    //
    // This is all handled by GetPackagePathByFullName2IfSupported() so just ask it for the path
    std::wstring packagePath{ ::AppModel::Package::GetPath<std::wstring>(packageFullName, packagePathType) };
    if (!packagePath.empty())
    {
        std::filesystem::path absoluteFilename{ packagePath };
        absoluteFilename /= filename;
        if (std::filesystem::exists(absoluteFilename))
        {
            return absoluteFilename;
        }
    }
    return std::filesystem::path{};
}

inline std::filesystem::path get_package_file(
    PCWSTR packageFullName,
    _In_ PCWSTR filename,
    _In_ GetPackageFilePathOptions options)
{
    // Search External location
    std::filesystem::path path;
    if (IsPathSupported_ExternalLocation())
    {
        if (WI_IsFlagSet(options, GetPackageFilePathOptions_SearchUserExternalPath))
        {
            if (WI_IsFlagSet(options, GetPackageFilePathOptions_SearchMachineExternalPath))
            {
                // EffectiveExternal == UserExternal if package/user has one else MachineExternal
                path = get_package_file_for_location(packageFullName, filename, PackagePathType_EffectiveExternal);
            }
            else
            {
                path = get_package_file_for_location(packageFullName, filename, PackagePathType_UserExternal);
            }
        }
        else if (WI_IsFlagSet(options, GetPackageFilePathOptions_SearchMachineExternalPath))
        {
            path = get_package_file_for_location(packageFullName, filename, PackagePathType_MachineExternal);
        }
    }
    if (path.empty())
    {
        // Search Mutable location
        if (IsPathSupported_Mutable() && WI_IsFlagSet(options, GetPackageFilePathOptions_SearchMutablePath))
        {
            path = get_package_file_for_location(packageFullName, filename, PackagePathType_Mutable);
        }
        if (path.empty())
        {
            // Search Install location
            if (WI_IsFlagSet(options, GetPackageFilePathOptions_SearchInstallPath))
            {
                path = get_package_file_for_location(packageFullName, filename, PackagePathType_Install);
            }
        }
    }
    return path;
}

inline std::filesystem::path get_package_file(
    PCWSTR packageFullName,
    _In_ PCWSTR filename,
    _In_ GetPackageFilePathOptions effectiveOptions,
    PACKAGE_INFO_REFERENCE packageInfoReference)
{
    // Does the package's properties match our search criteria?
    if (!is_match_for_package_properties(packageFullName, effectiveOptions, packageInfoReference))
    {
        return std::filesystem::path{};
    }

    // Search the package's locations for the file
    return get_package_file(packageFullName, filename, effectiveOptions);
}

inline GetPackageFilePathOptions ToEffectiveOptions_AllSupportedPaths()
{
    // 'All' locations supported by the current system is one of...
    //   * Install
    //   * Install | Mutable
    //   * Install | Mutable | ExternalLocation
    if (IsPathSupported_ExternalLocation())
    {
        return GetPackageFilePathOptions_SearchInstallPath |
               GetPackageFilePathOptions_SearchMutablePath |
               GetPackageFilePathOptions_SearchMachineExternalPath |
               GetPackageFilePathOptions_SearchUserExternalPath;
    }
    else if (IsPathSupported_Mutable())
    {
        return GetPackageFilePathOptions_SearchInstallPath |
               GetPackageFilePathOptions_SearchMutablePath;
    }
    else
    {
        return GetPackageFilePathOptions_SearchInstallPath;
    }
}

inline GetPackageFilePathOptions ToEffectiveOptions(
    GetPackageFilePathOptions options)
{
    // Determine all supported locations and cache for reuse
    // (safe because the answer can't change during process lifetime)
    static const auto allSupportedLocations{ ToEffectiveOptions_AllSupportedPaths() };

    // All options thare are locations (i.e. GetPackageFilePathOptions_Search*Path)
    constexpr auto locationOptions{
        GetPackageFilePathOptions_SearchInstallPath |
        GetPackageFilePathOptions_SearchMutablePath |
        GetPackageFilePathOptions_SearchMachineExternalPath |
        GetPackageFilePathOptions_SearchUserExternalPath
    };

    // All options that aren't locations (i.e. not GetPackageFilePathOptions_Search*Path)
    constexpr auto nonLocationOptions{
       GetPackageFilePathOptions_SearchMainPackages |
       GetPackageFilePathOptions_SearchFrameworkPackages |
       GetPackageFilePathOptions_SearchOptionalPackages |
       GetPackageFilePathOptions_SearchResourcePackages |
       GetPackageFilePathOptions_SearchBundlePackages |
       GetPackageFilePathOptions_SearchHostRuntimeDependencies
    };

    // If options == None then use default behavior (search everything)
    if (options == GetPackageFilePathOptions_None)
    {
        return allSupportedLocations | nonLocationOptions;
    }

    // Break options specified into location and non-location bits
    const auto locationOptionsPresent{ options & locationOptions };
    const auto nonLocationOptionsPresent{ options & nonLocationOptions };

    // Compute the effective options
    auto effectiveOptions{ GetPackageFilePathOptions_None };

    // If Search*Path are all clear then search them all
    // where * = Install | Mutable | MachineExternal | UserExternal
    if (locationOptionsPresent == GetPackageFilePathOptions_None)
    {
        effectiveOptions |= allSupportedLocations;
    }
    else
    {
        effectiveOptions |= (locationOptionsPresent & allSupportedLocations);
    }

    // If Search*Dependencies are all clear then search them all
    // where * = Main | Framework | Optional | Resource | Bundle | HostRuntime
    //
    // NOTE: HostRuntime isn't a PackageType but little white lie here for our filtering.
    //       For example, a Main package shouldn't be searched given options=SearchFrameworkDependnecies
    //       but it should be search if the Main package declares a <HostRuntimeDependency> and
    //       options=SearchFrameworkDependencies | SearchHostRuntimeDependencies.
    if (nonLocationOptionsPresent == GetPackageFilePathOptions_None)
    {
        effectiveOptions |= nonLocationOptions;
    }
    else
    {
        effectiveOptions |= nonLocationOptionsPresent;
    }

    return effectiveOptions;
}
}

STDAPI_(BOOL) WindowsAppRuntime_IsPackageFeatureSupported(
    PackageFeature feature) noexcept
{
    if (!WinAppSdk::Containment::IsChangeEnabled<WINAPPSDK_CHANGEID_62800606>())
    {
        return FALSE;
    }

    switch (feature)
    {
        case PackageFeature_PackagePath_Mutable:
        {
            // Supported on Windows >= 19H1
            return ::WindowsVersion::IsWindows10_19H1OrGreater() ? TRUE : FALSE;
        }
        case PackageFeature_PackagePath_ExternalLocation:
        {
            // Supported on Windows >= VB (20H1)
            return ::WindowsVersion::IsWindows10_20H1OrGreater() ? TRUE : FALSE;
        }
    }

    std::ignore = LOG_HR_MSG(E_INVALIDARG, "PackageFeature:%d", static_cast<int>(feature));
    return FALSE;
}

STDAPI GetPackageFilePath(
    PCWSTR packageFullName,
    _In_ PCWSTR filename,
    _In_ GetPackageFilePathOptions options,
    _Outptr_result_maybenull_ PWSTR* packageFile) noexcept try
{
    if (!WinAppSdk::Containment::IsChangeEnabled<WINAPPSDK_CHANGEID_62800606>())
    {
        return E_NOTIMPL;
    }

    auto logTelemetry{ PackageTelemetry::GetPackageFilePath::Start(filename, options, packageFullName) };

    *packageFile = nullptr;

    RETURN_HR_IF(E_INVALIDARG, ::Microsoft::Foundation::String::IsNullOrEmpty(filename));

    // If packageFullName = NULL or "" use the caller's package identity
    WCHAR packageFullNameBuffer[PACKAGE_FULL_NAME_MAX_LENGTH + 1]{};
    if (::Microsoft::Foundation::String::IsNullOrEmpty(packageFullName))
    {
        std::uint32_t packageFullNameBufferLength{ ARRAYSIZE(packageFullNameBuffer) };
        RETURN_IF_WIN32_ERROR(::GetCurrentPackageFullName(&packageFullNameBufferLength, packageFullNameBuffer));
        packageFullName = packageFullNameBuffer;
    }

    // Let's do it...
    const auto effectiveOptions{ appmodel::ToEffectiveOptions(options) };
    wil::unique_package_info_reference packageInfoReference;
    auto rc{ ::OpenPackageInfoByFullName(packageFullName, 0, wil::out_param(packageInfoReference)) };
    if (rc != ERROR_SUCCESS)
    {
        const auto hr{ HRESULT_FROM_WIN32(rc) };
        if (hr == HRESULT_FROM_WIN32(ERROR_NOT_FOUND))
        {
            // Package not found == File not found
            return S_OK;
        }
        THROW_WIN32_MSG(rc, "OpenPackageInfoByFullName(%ls,...)", packageFullName);
    }
    auto path{ appmodel::get_package_file(packageFullName, filename, effectiveOptions, packageInfoReference.get()) };
    if (!path.empty())
    {
        auto absoluteFilename{ wil::make_process_heap_string(path.c_str()) };
        *packageFile = absoluteFilename.release();
    }

    logTelemetry.Stop();

    return S_OK;
}
CATCH_RETURN();

STDAPI GetPackageFilePathInPackageGraph(
    _In_ PCWSTR filename,
    _In_ GetPackageFilePathOptions options,
    _Outptr_result_maybenull_ PWSTR* packageFile) noexcept try
{
    if (!WinAppSdk::Containment::IsChangeEnabled<WINAPPSDK_CHANGEID_62800606>())
    {
        return E_NOTIMPL;
    }

    auto logTelemetry{ PackageTelemetry::GetPackageFilePathInPackageGraph::Start(filename, options) };

    *packageFile = nullptr;

    RETURN_HR_IF(E_INVALIDARG, ::Microsoft::Foundation::String::IsNullOrEmpty(filename));

    // Compute the effective options
    const auto effectiveOptions{ appmodel::ToEffectiveOptions(options) };

    // Search the package graph
    //
    // Ideally we'd pass our filtering needs down to package graph query API (e.g. GetCurrentPackageGraph)
    // but it doesn't quite give us the semantics we need, so we'll do it the hard way
    constexpr std::uint32_t flags{ PACKAGE_FILTER_BUNDLE | PACKAGE_FILTER_HEAD | PACKAGE_FILTER_DIRECT | PACKAGE_FILTER_RESOURCE | PACKAGE_FILTER_OPTIONAL | PACKAGE_FILTER_HOSTRUNTIME | PACKAGE_FILTER_STATIC | PACKAGE_FILTER_DYNAMIC | PACKAGE_INFORMATION_BASIC };
    std::uint32_t packageGraphCount{};
    const PACKAGE_INFO* packageInfos{};
    wil::unique_cotaskmem_ptr<BYTE[]> buffer;
    RETURN_IF_FAILED(::AppModel::PackageGraph::GetCurrentPackageGraph(flags, packageGraphCount, packageInfos, buffer));
    for (std::uint32_t index=0; index < packageGraphCount; ++index)
    {
        const auto& packageInfo{ packageInfos[index] };

        // Does the package's properties match our search criteria?
        const GetPackageFilePathOptions packagePathOptions{ appmodel::package_properties_to_options(packageInfo.flags) };
        if (!appmodel::is_match_for_package_properties(effectiveOptions, packagePathOptions))
        {
            continue;
        }

        // This package is included in our search. Check for the file
        const auto packageFullName{ packageInfo.packageFullName };
        auto path{ appmodel::get_package_file(packageFullName, filename, effectiveOptions) };
        if (!path.empty())
        {
            auto absoluteFilename{ wil::make_process_heap_string(path.c_str()) };
            *packageFile = absoluteFilename.release();
            break;
        }
    }

    logTelemetry.Stop();

    return S_OK;
}
CATCH_RETURN();
