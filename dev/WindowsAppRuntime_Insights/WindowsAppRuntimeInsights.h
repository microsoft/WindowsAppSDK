// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#pragma once

#if __has_include(<wil/tracelogging.h>)
#ifndef __WINDOWSAPPRUNTIMEINSIGHTS_INCLUDED
#define __WINDOWSAPPRUNTIMEINSIGHTS_INCLUDED

#ifdef __WIL_TRACELOGGING_H_INCLUDED
#error "WIL Tracelogging.h must not be explicitly included when including this file"
#endif

#include <wil/resource.h>
#include <memory>
#include <new>
#include <strsafe.h>
#include <string>
#include <appmodel.h>
    namespace Microsoft::WindowsAppRuntime::Insights
    {
    namespace details
    {
    // Load the resource DLL only from trusted, explicit locations. Avoiding a bare-name
    // LoadLibrary call prevents current-directory/PATH probing, which can stall on dead UNC paths.
    // This helper is used by public TraceLogging code, so allocation and lookup remain non-throwing.
    inline wil::unique_hmodule LoadResourceModule() noexcept
    {
        constexpr PCWSTR c_resourceDllName{ L"Microsoft.WindowsAppRuntime.Insights.Resource.dll" };
        DWORD lastError{ ERROR_MOD_NOT_FOUND };

        auto loadFromDirectory{ [&](PCWSTR directory) -> wil::unique_hmodule {
            if (!directory || !*directory)
            {
                return {};
            }

            const auto directoryLength{ ::wcslen(directory) };
            const auto resourceDllNameLength{ ::wcslen(c_resourceDllName) };
            const bool needsSeparator{ directory[directoryLength - 1] != L'\\' && directory[directoryLength - 1] != L'/' };
            const auto capacity{ directoryLength + (needsSeparator ? 1u : 0u) + resourceDllNameLength + 1u };
            auto resourceDllPath{ std::unique_ptr<WCHAR[]>(new (std::nothrow) WCHAR[capacity]) };
            if (!resourceDllPath)
            {
                lastError = ERROR_NOT_ENOUGH_MEMORY;
                return {};
            }

            if (FAILED(::StringCchCopyW(resourceDllPath.get(), capacity, directory)) ||
                (needsSeparator && FAILED(::StringCchCatW(resourceDllPath.get(), capacity, L"\\"))) ||
                FAILED(::StringCchCatW(resourceDllPath.get(), capacity, c_resourceDllName)))
            {
                lastError = ERROR_INSUFFICIENT_BUFFER;
                return {};
            }

            const auto attributes{ ::GetFileAttributesW(resourceDllPath.get()) };
            if ((attributes == INVALID_FILE_ATTRIBUTES) || WI_IsFlagSet(attributes, FILE_ATTRIBUTE_DIRECTORY))
            {
                return {};
            }

            wil::unique_hmodule module{ ::LoadLibraryExW(resourceDllPath.get(), nullptr, 0) };
            if (!module)
            {
                lastError = ::GetLastError();
            }
            return module;
        } };

        auto loadFromModuleDirectory{ [&](HMODULE moduleToSearch) -> wil::unique_hmodule {
            DWORD capacity{ MAX_PATH };
            for (;;)
            {
                auto modulePath{ std::unique_ptr<WCHAR[]>(new (std::nothrow) WCHAR[capacity]) };
                if (!modulePath)
                {
                    lastError = ERROR_NOT_ENOUGH_MEMORY;
                    return {};
                }

                const auto length{ ::GetModuleFileNameW(moduleToSearch, modulePath.get(), capacity) };
                if (length == 0)
                {
                    return {};
                }
                if (length < capacity)
                {
                    auto filename{ ::wcsrchr(modulePath.get(), L'\\') };
                    if (!filename)
                    {
                        return {};
                    }
                    *filename = L'\0';
                    return loadFromDirectory(modulePath.get());
                }
                if (capacity > 32768u / 2u)
                {
                    lastError = ERROR_INSUFFICIENT_BUFFER;
                    return {};
                }
                capacity *= 2u;
            }
        } };

        HMODULE thisModule{};
        if (::GetModuleHandleExW(
                GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                reinterpret_cast<PCWSTR>(&LoadResourceModule),
                &thisModule))
        {
            if (auto module{ loadFromModuleDirectory(thisModule) })
            {
                return module;
            }
        }

        // Include dynamically-added framework packages used by unpackaged applications.
        const UINT32 packageFilter{
            PACKAGE_FILTER_HEAD | PACKAGE_FILTER_DIRECT | PACKAGE_FILTER_STATIC |
            PACKAGE_FILTER_DYNAMIC | PACKAGE_INFORMATION_BASIC };
        UINT32 bufferLength{};
        UINT32 count{};
        if (::GetCurrentPackageInfo(packageFilter, &bufferLength, nullptr, &count) == ERROR_INSUFFICIENT_BUFFER)
        {
            auto buffer{ std::unique_ptr<BYTE[]>(new (std::nothrow) BYTE[bufferLength]) };
            if (!buffer)
            {
                ::SetLastError(ERROR_NOT_ENOUGH_MEMORY);
                return {};
            }
            if (::GetCurrentPackageInfo(packageFilter, &bufferLength, buffer.get(), &count) == ERROR_SUCCESS)
            {
                const auto packageInfo{ reinterpret_cast<const PACKAGE_INFO*>(buffer.get()) };
                for (UINT32 index{}; index < count; ++index)
                {
                    if (packageInfo[index].path)
                    {
                        if (auto module{ loadFromDirectory(packageInfo[index].path) })
                        {
                            return module;
                        }
                    }
                }
            }
        }

        if (auto module{ loadFromModuleDirectory(nullptr) })
        {
            return module;
        }

        ::SetLastError(lastError);
        return {};
    }
    }
    enum class TraceLoggingInformationFlags : std::uint32_t
    {
        None = 0,
        IsDebuggerPresent = 0x00000001,
        IsPackagedProcess = 0x00000002,
        IsSelfContained = 0x00000004,
    };
    DEFINE_ENUM_FLAG_OPERATORS(TraceLoggingInformationFlags)

    class RuntimeInformation
    {
    public:
        static std::string WindowsAppRuntimeVersion()
        {
            const uint32_t c_versionResourceId{ 10000 };
            static std::string version{ LoadStringFromResource(c_versionResourceId) };
            return version;
        }

        static std::string WindowsAppRuntimeChannel()
        {
            const uint32_t c_channelResourceId{ 10001 };
            static std::string channel{ LoadStringFromResource(c_channelResourceId) };
            return channel;
        }

        // Inlined from the canonical implementations (see for reference):
        //   IsPackagedProcess: dev/Common/AppModel.Identity.IsPackagedProcess.h
        //   IsSelfContained:   dev/Common/WindowsAppRuntime.SelfContained.h / .cpp
        // Duplicated here to avoid exposing those headers as public API.
        static std::uint32_t TraceLoggingInformationFlags()
        {
            static std::uint32_t flags{ []() -> std::uint32_t {
                auto f{ Insights::TraceLoggingInformationFlags::None };

                if (wil::details::IsDebuggerPresent())
                {
                    f |= Insights::TraceLoggingInformationFlags::IsDebuggerPresent;
                }

                {
                    UINT32 n{};
                    const auto rc{ ::GetCurrentPackageFullName(&n, nullptr) };
                    if ((rc != APPMODEL_ERROR_NO_PACKAGE) && (rc != ERROR_INSUFFICIENT_BUFFER))
                    {
                        LOG_HR(HRESULT_FROM_WIN32(rc));
                    }
                    else if (rc == ERROR_INSUFFICIENT_BUFFER)
                    {
                        f |= Insights::TraceLoggingInformationFlags::IsPackagedProcess;
                    }
                }

                {
                    auto module{ ::GetModuleHandleW(L"Microsoft.WindowsAppRuntime.dll") };
                    if (module)
                    {
                        using IsSelfContainedFn = HRESULT(__stdcall*)(BOOL*);
                        auto fn{ reinterpret_cast<IsSelfContainedFn>(::GetProcAddress(module, "WindowsAppRuntime_IsSelfContained")) };
                        if (fn)
                        {
                            BOOL result{};
                            if (SUCCEEDED_LOG(fn(&result)) && result)
                            {
                                f |= Insights::TraceLoggingInformationFlags::IsSelfContained;
                            }
                        }
                    }
                }

                return static_cast<std::uint32_t>(f);
            }() };
            return flags;
        }

    private:
        static std::string LoadStringFromResource(uint32_t id)
        {
            const uint32_t c_ResourceMaxLength{ 100 };
            char resourceValue[c_ResourceMaxLength]{};
            static wil::unique_hmodule module{ LoadResourceModule() };
            if (module)
            {
                const auto resourceValueLength{ ::LoadStringA(module.get(), id, resourceValue, ARRAYSIZE(resourceValue)) };
                LOG_LAST_ERROR_IF_MSG(resourceValueLength == 0, "Failed to load resource string. id: %u", id);
            }
            return resourceValue;
        }

        static wil::unique_hmodule LoadResourceModule() noexcept
        {
            // This public header is used from TraceLogging call sites, including noexcept paths.
            // Keep all lookup and allocation failures non-throwing at this boundary.
            try
            {
                auto resourceDllHandle{ details::LoadResourceModule() };
                LOG_LAST_ERROR_IF_NULL_MSG(resourceDllHandle, "Unable to load resource dll. %ls", L"Microsoft.WindowsAppRuntime.Insights.Resource.dll");
                return resourceDllHandle;
            }
            catch (...)
            {
                LOG_HR_MSG(E_OUTOFMEMORY, "Unable to resolve resource dll path");
                return {};
            }
        }
    };
    }

    #define _GENERIC_PARTB_FIELDS_ENABLED \
            TraceLoggingStruct(4, "COMMON_WINDOWSAPPSDK_PARAMS"), \
            TraceLoggingString(::Microsoft::WindowsAppRuntime::Insights::RuntimeInformation::WindowsAppRuntimeVersion().c_str(), "Version"), \
            TraceLoggingString(::Microsoft::WindowsAppRuntime::Insights::RuntimeInformation::WindowsAppRuntimeChannel().c_str(), "WindowsAppSDKChannel"), \
            TraceLoggingUInt32(::Microsoft::WindowsAppRuntime::Insights::RuntimeInformation::TraceLoggingInformationFlags(), "Flags"), \
            TraceLoggingBool(true, "UTCReplace_AppSessionGuid")

    #include <wil/tracelogging.h>

#endif // __WINDOWSAPPRUNTIMEINSIGHTS_INCLUDED
#else
#error "WIL package must be referenced before including this header"
#endif
