// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#include "pch.h"

#include "M.W.A.Package.h"
#include "Microsoft.Windows.ApplicationModel.Package.g.cpp"

#include "package_runtime.h"

#include "PackageTelemetry.h"

#include "PackageContainment.h"

#include <FrameworkUdk/Containment.h>

namespace winrt::Microsoft::Windows::ApplicationModel::implementation
{
    static_assert(static_cast<std::int32_t>(PackageFeature::PackagePath_Mutable) == static_cast<std::int32_t>(::PackageFeature_PackagePath_Mutable), "PackageFeature::PackagePath_Mutable != PackageFeature_PackagePath_Mutable");
    static_assert(static_cast<std::int32_t>(PackageFeature::PackagePath_ExternalLocation) == static_cast<std::int32_t>(::PackageFeature_PackagePath_ExternalLocation), "PackageFeature::PackagePath_ExternalLocation != PackageFeature_PackagePath_ExternalLocation");

    static_assert(static_cast<std::int32_t>(GetFilePathOptions::None) == static_cast<std::int32_t>(::GetPackageFilePathOptions_None), "GetFilePathOptions::None != FindPackageFileOptions_None");
    static_assert(static_cast<std::int32_t>(GetFilePathOptions::SearchInstallPath) == static_cast<std::int32_t>(::GetPackageFilePathOptions_SearchInstallPath), "GetFilePathOptions::SearchInstallPath != GetPackageFilePathOptions_SearchInstallPath");
    static_assert(static_cast<std::int32_t>(GetFilePathOptions::SearchMutablePath) == static_cast<std::int32_t>(::GetPackageFilePathOptions_SearchMutablePath), "GetFilePathOptions::SearchMutablePath != GetPackageFilePathOptions_SearchMutablePath");
    static_assert(static_cast<std::int32_t>(GetFilePathOptions::SearchMachineExternalPath) == static_cast<std::int32_t>(::GetPackageFilePathOptions_SearchMachineExternalPath), "GetFilePathOptions::SearchMachineExternalPath != GetPackageFilePathOptions_SearchMachineExternalPath");
    static_assert(static_cast<std::int32_t>(GetFilePathOptions::SearchUserExternalPath) == static_cast<std::int32_t>(::GetPackageFilePathOptions_SearchUserExternalPath), "GetFilePathOptions::SearchUserExternalPath != GetPackageFilePathOptions_SearchUserExternalPath");
    static_assert(static_cast<std::int32_t>(GetFilePathOptions::SearchMainPackages) == static_cast<std::int32_t>(::GetPackageFilePathOptions_SearchMainPackages), "GetFilePathOptions::SearchMainPackages!= GetPackageFilePathOptions_SearchMainPackages");
    static_assert(static_cast<std::int32_t>(GetFilePathOptions::SearchFrameworkPackages) == static_cast<std::int32_t>(::GetPackageFilePathOptions_SearchFrameworkPackages), "GetFilePathOptions::SearchFrameworkPackages!= GetPackageFilePathOptions_SearchFrameworkPackages");
    static_assert(static_cast<std::int32_t>(GetFilePathOptions::SearchOptionalPackages) == static_cast<std::int32_t>(::GetPackageFilePathOptions_SearchOptionalPackages), "GetFilePathOptions::SearchOptionalPackages!= GetPackageFilePathOptions_SearchOptionalPackages");
    static_assert(static_cast<std::int32_t>(GetFilePathOptions::SearchResourcePackages) == static_cast<std::int32_t>(::GetPackageFilePathOptions_SearchResourcePackages), "GetFilePathOptions::SearchResourcePackages!= GetPackageFilePathOptions_SearchResourcePackages");
    static_assert(static_cast<std::int32_t>(GetFilePathOptions::SearchBundlePackages) == static_cast<std::int32_t>(::GetPackageFilePathOptions_SearchBundlePackages), "GetFilePathOptions::SearchBundlePackages!= GetPackageFilePathOptions_SearchBundlePackages");
    static_assert(static_cast<std::int32_t>(GetFilePathOptions::SearchHostRuntimeDependencies) == static_cast<std::int32_t>(::GetPackageFilePathOptions_SearchHostRuntimeDependencies), "GetFilePathOptions::SearchHostRuntimeDependencies!= GetPackageFilePathOptions_SearchHostRuntimeDependencies");

    bool Package::IsFeatureSupported(winrt::Microsoft::Windows::ApplicationModel::PackageFeature const& feature)
    {
        if (!WinAppSdk::Containment::IsChangeEnabled<WINAPPSDK_CHANGEID_62800606>())
        {
            return false;
        }
        return ::WindowsAppRuntime_IsPackageFeatureSupported(static_cast<::PackageFeature>(feature));
    }
    hstring Package::GetFilePath(hstring const& filename)
    {
        return GetFilePath(filename, winrt::hstring{});
    }
    hstring Package::GetFilePath(hstring const& filename, hstring const& packageFullName)
    {
        return GetFilePath(filename, packageFullName, GetFilePathOptions::None);
    }
    hstring Package::GetFilePath(hstring const& filename, hstring const& packageFullName, winrt::Microsoft::Windows::ApplicationModel::GetFilePathOptions const& options)
    {
        if (!WinAppSdk::Containment::IsChangeEnabled<WINAPPSDK_CHANGEID_62800606>())
        {
            throw winrt::hresult_not_implemented();
        }

        wil::unique_process_heap_ptr<WCHAR> packageFile;
        THROW_IF_FAILED_MSG(::GetPackageFilePath(packageFullName.c_str(), filename.c_str(), static_cast<::GetPackageFilePathOptions>(options), wil::out_param(packageFile)),
                            "PackageFullName=%ls Options=0x%X Filename=%ls", packageFullName.c_str(), static_cast<std::int32_t>(options), filename.c_str());
        if (!packageFile)
        {
            return winrt::hstring{};
        }
        return winrt::hstring{ packageFile.get() };
    }
}
