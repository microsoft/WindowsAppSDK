// Copyright (c) Microsoft Corporation.
// Licensed under the MIT License.

#include "pch.h"
#include "..\AccessControl\Security.AccessControl.h"
#include "..\Package\package_runtime.h"

extern "C" int32_t __stdcall WINRT_GetActivationFactory(void* classId, void** factory) noexcept;

namespace
{
    HMODULE LoadFoundation() noexcept
    {
        // Old manifests register Foundation classes against Microsoft.WindowsAppRuntime.dll.
        // Only those activations need Foundation. Pin its module for returned factories/objects.
        static HMODULE const module = []() noexcept -> HMODULE
        {
            try
            {
                auto path = wil::GetModuleFileNameW<std::wstring>(wil::GetModuleInstanceHandle());
                path.resize(path.find_last_of(L'\\') + 1);
                path += L"Microsoft.WindowsAppRuntime.Foundation.dll";
                return LoadLibraryExW(path.c_str(), nullptr, LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
            }
            catch (...)
            {
                return nullptr;
            }
        }();
        return module;
    }

    template<typename Function>
    Function GetFoundationExport(PCSTR name) noexcept
    {
        const auto module = LoadFoundation();
        return module ? reinterpret_cast<Function>(GetProcAddress(module, name)) : nullptr;
    }
}

STDAPI GetSecurityDescriptorForAppContainerNames(
    UINT32 accessRequestCount, const AppContainerNameAndAccess* accessRequests,
    PSID principal, UINT32 principalAccessMask,
    PSECURITY_DESCRIPTOR* securityDescriptor, UINT32* securityDescriptorSize)
{
    const auto function = GetFoundationExport<decltype(&GetSecurityDescriptorForAppContainerNames)>(
        "GetSecurityDescriptorForAppContainerNames");
    RETURN_HR_IF(HRESULT_FROM_WIN32(ERROR_MOD_NOT_FOUND), !function);
    return function(accessRequestCount, accessRequests, principal, principalAccessMask, securityDescriptor, securityDescriptorSize);
}

STDAPI GetPackageFilePath(PCWSTR packageFullName, PCWSTR filename,
    GetPackageFilePathOptions options, PWSTR* packageFile) noexcept
{
    const auto function = GetFoundationExport<decltype(&GetPackageFilePath)>("GetPackageFilePath");
    RETURN_HR_IF(HRESULT_FROM_WIN32(ERROR_MOD_NOT_FOUND), !function);
    return function(packageFullName, filename, options, packageFile);
}

STDAPI GetPackageFilePathInPackageGraph(PCWSTR filename,
    GetPackageFilePathOptions options, PWSTR* packageFile) noexcept
{
    const auto function = GetFoundationExport<decltype(&GetPackageFilePathInPackageGraph)>("GetPackageFilePathInPackageGraph");
    RETURN_HR_IF(HRESULT_FROM_WIN32(ERROR_MOD_NOT_FOUND), !function);
    return function(filename, options, packageFile);
}

STDAPI_(BOOL) WindowsAppRuntime_IsPackageFeatureSupported(PackageFeature feature) noexcept
{
    const auto function = GetFoundationExport<decltype(&WindowsAppRuntime_IsPackageFeatureSupported)>(
        "WindowsAppRuntime_IsPackageFeatureSupported");
    return function ? function(feature) : FALSE;
}

extern "C" HRESULT __stdcall BaseGetActivationFactory(void* classId, void** factory) noexcept
{
    const auto hr = WINRT_GetActivationFactory(classId, factory);
    if (hr != CLASS_E_CLASSNOTAVAILABLE)
    {
        return hr;
    }
    const auto module = LoadFoundation();
    if (module)
    {
        using GetFactory = HRESULT(__stdcall*)(void*, void**);
        const auto getFactory = reinterpret_cast<GetFactory>(GetProcAddress(module, "DllGetActivationFactory"));
        if (getFactory)
        {
            return getFactory(classId, factory);
        }
    }
    return hr;
}

extern "C" HRESULT __stdcall DllGetClassObject(GUID const& classId, GUID const& interfaceId, void** result)
{
    *result = nullptr;
    const auto module = LoadFoundation();
    if (module)
    {
        using GetClassObject = HRESULT(__stdcall*)(GUID const&, GUID const&, void**);
        const auto getClassObject = reinterpret_cast<GetClassObject>(GetProcAddress(module, "DllGetClassObject"));
        if (getClassObject)
        {
            return getClassObject(classId, interfaceId, result);
        }
    }
    return CLASS_E_CLASSNOTAVAILABLE;
}
