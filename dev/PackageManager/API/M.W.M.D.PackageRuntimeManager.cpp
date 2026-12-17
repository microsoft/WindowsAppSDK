// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#include "pch.h"
#include "M.W.M.D.PackageRuntimeManager.h"
#include "Microsoft.Windows.Management.Deployment.PackageRuntimeManager.g.cpp"

#include "M.W.M.D.PackageSetItemRuntimeDisposition.h"
#include "M.W.M.D.PackageSetRuntimeDisposition.h"

#include <MsixDynamicDependency.h>
#include <wil_msixdynamicdependency.h>

namespace winrt::Microsoft::Windows::Management::Deployment::implementation
{
    winrt::Microsoft::Windows::Management::Deployment::PackageRuntimeManager PackageRuntimeManager::GetDefault()
    {
        return winrt::make<winrt::Microsoft::Windows::Management::Deployment::implementation::PackageRuntimeManager>();
    }
    winrt::Microsoft::Windows::Management::Deployment::PackageSetRuntimeDisposition PackageRuntimeManager::AddPackageSet(winrt::Microsoft::Windows::Management::Deployment::PackageSet const& packageSet)
    {
        winrt::Microsoft::Windows::ApplicationModel::DynamicDependency::CreatePackageDependencyOptions createOptions;
        winrt::Microsoft::Windows::ApplicationModel::DynamicDependency::AddPackageDependencyOptions addOptions;
        return AddPackageSet(packageSet, createOptions, addOptions);
    }
    winrt::Microsoft::Windows::Management::Deployment::PackageSetRuntimeDisposition PackageRuntimeManager::AddPackageSet(winrt::Microsoft::Windows::Management::Deployment::PackageSet const& packageSet, winrt::Microsoft::Windows::ApplicationModel::DynamicDependency::CreatePackageDependencyOptions const& createOptions, winrt::Microsoft::Windows::ApplicationModel::DynamicDependency::AddPackageDependencyOptions const& addOptions)
    {
        // Check parameter(s)
        Validate(packageSet);
        Validate(createOptions);
        Validate(addOptions);

        winrt::Microsoft::Windows::Management::Deployment::PackageSetRuntimeDisposition packageSetRuntimeDisposition;
        packageSetRuntimeDisposition.PackageSetId(packageSet.Id());
        auto packageSetItemRuntimeDispositions{ packageSetRuntimeDisposition.PackageSetItemRuntimeDispositions() };

        const auto packageSetItems{ packageSet.Items() };
        for (const winrt::Microsoft::Windows::Management::Deployment::PackageSetItem& packageSetItem : packageSetItems)
        {
            auto packageSetItemRuntimeDisposition{ AddPackageSetItem(packageSetItem, createOptions, addOptions) };
            packageSetItemRuntimeDispositions.Append(packageSetItemRuntimeDisposition);
        }

        return packageSetRuntimeDisposition;
    }
    void PackageRuntimeManager::RemovePackageSet(winrt::Microsoft::Windows::Management::Deployment::PackageSetRuntimeDisposition const& packageSetRuntimeDisposition)
    {
        const auto packageSetItemRuntimeDispositions{ packageSetRuntimeDisposition.PackageSetItemRuntimeDispositions() };
        for (const winrt::Microsoft::Windows::Management::Deployment::PackageSetItemRuntimeDisposition& packageSetItemRuntimeDisposition : packageSetItemRuntimeDispositions)
        {
            RemovePackageSetItem(packageSetItemRuntimeDisposition);
        }
    }

    winrt::Microsoft::Windows::Management::Deployment::PackageSetItemRuntimeDisposition PackageRuntimeManager::AddPackageSetItem(winrt::Microsoft::Windows::Management::Deployment::PackageSetItem const& packageSetItem, winrt::Microsoft::Windows::ApplicationModel::DynamicDependency::CreatePackageDependencyOptions const& createOptions, winrt::Microsoft::Windows::ApplicationModel::DynamicDependency::AddPackageDependencyOptions const& addOptions)
    {
        auto createPackageDependencyOptions{ MddCreatePackageDependencyOptions::None };
        WI_SetFlagIf(createPackageDependencyOptions, MddCreatePackageDependencyOptions::DoNotVerifyDependencyResolution, !createOptions.VerifyDependencyResolution());
        const auto version{ packageSetItem.MinVersion() };
        PACKAGE_VERSION minVersion{};
        minVersion.Major = version.Major;
        minVersion.Minor = version.Minor;
        minVersion.Build = version.Build;
        minVersion.Revision = version.Revision;
        wil::unique_process_heap_string packageDependencyId;
        THROW_IF_FAILED(MddTryCreatePackageDependency(nullptr, packageSetItem.PackageFamilyName().c_str(),
            minVersion, static_cast<MddPackageDependencyProcessorArchitectures>(packageSetItem.ProcessorArchitectureFilter()),
            static_cast<MddPackageDependencyLifetimeKind>(createOptions.LifetimeArtifactKind()),
            createOptions.LifetimeArtifact().c_str(), createPackageDependencyOptions, &packageDependencyId));

        auto addPackageDependencyOptions{ MddAddPackageDependencyOptions::None };
        WI_SetFlagIf(addPackageDependencyOptions, MddAddPackageDependencyOptions::PrependIfRankCollision, addOptions.PrependIfRankCollision());
        wil::unique_mdd_package_dependency_context mddPackageDependencyContext{};
        wil::unique_process_heap_string packageFullName;
        THROW_IF_FAILED(MddAddPackageDependency(packageDependencyId.get(), addOptions.Rank(),
            addPackageDependencyOptions, &mddPackageDependencyContext, &packageFullName));

        auto packageSetItemRuntimeDisposition{ winrt::make<winrt::Microsoft::Windows::Management::Deployment::implementation::PackageSetItemRuntimeDisposition>(
            packageSetItem.Id(), packageFullName.get(), packageDependencyId.get(), mddPackageDependencyContext.get()) };
        mddPackageDependencyContext.reset();
        return packageSetItemRuntimeDisposition;
    }

    void PackageRuntimeManager::RemovePackageSetItem(winrt::Microsoft::Windows::Management::Deployment::PackageSetItemRuntimeDisposition const& packageSetItemRuntimeDisposition)
    {
        const auto packageDependencyContextId{ packageSetItemRuntimeDisposition.PackageDependencyContextId() };
        MddRemovePackageDependency(reinterpret_cast<MDD_PACKAGEDEPENDENCY_CONTEXT>(static_cast<INT_PTR>(packageDependencyContextId.Id)));

        const auto packageDependencyId{ packageSetItemRuntimeDisposition.PackageDependencyId() };
        MddDeletePackageDependency(packageDependencyId.c_str());
    }

    void PackageRuntimeManager::Validate(winrt::Microsoft::Windows::Management::Deployment::PackageSet const& packageSet) const
    {
        THROW_HR_IF(E_INVALIDARG, packageSet.Id().empty());
        const auto& packageSetItems{ packageSet.Items() };
        THROW_HR_IF(E_INVALIDARG, packageSetItems.Size() == 0);
        for (const winrt::Microsoft::Windows::Management::Deployment::PackageSetItem& packageSetItem : packageSetItems)
        {
            Validate(packageSetItem);
        }
    }

    void PackageRuntimeManager::Validate(winrt::Microsoft::Windows::Management::Deployment::PackageSetItem const& packageSetItem) const
    {
        const auto packageFamilyName{ packageSetItem.PackageFamilyName() };
        THROW_IF_WIN32_ERROR_MSG(VerifyPackageFamilyName(packageFamilyName.c_str()), "PackageFamilyName:%ls", packageFamilyName.c_str());

        const auto packageUri{ packageSetItem.PackageUri() };
        THROW_HR_IF_NULL_MSG(E_INVALIDARG, packageUri, "PackageUri:<null>");
    }

    void PackageRuntimeManager::Validate(winrt::Microsoft::Windows::ApplicationModel::DynamicDependency::CreatePackageDependencyOptions const& /*options*/ ) const
    {
        // Nothing to do!
    }

    void PackageRuntimeManager::Validate(winrt::Microsoft::Windows::ApplicationModel::DynamicDependency::AddPackageDependencyOptions const& /*options*/) const
    {
        // Nothing to do!
    }
}
