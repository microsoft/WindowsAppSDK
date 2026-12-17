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
#include <string>
#include <appmodel.h>
    namespace Microsoft::WindowsAppRuntime::Insights
    {
    namespace details
    {
    // Loads Microsoft.WindowsAppRuntime.Insights.Resource.dll by full path from the directory of the module
    // containing this code, a package in the process' package graph, or the application's directory.
    // A bare-name LoadLibrary would also search the current directory and every PATH entry when the DLL isn't
    // present (e.g. self-contained apps), and each unreachable network PATH entry stalls the loader for seconds.
    // Returns null with GetLastError() == ERROR_MOD_NOT_FOUND if the DLL isn't in any of those locations.
    inline wil::unique_hmodule LoadResourceModule()
    {
        DWORD lastError{ ERROR_MOD_NOT_FOUND };
        {
            const std::wstring c_resourceDllName{ L"Microsoft.WindowsAppRuntime.Insights.Resource.dll" };

            auto loadFromDirectory{ [&](std::wstring path) -> wil::unique_hmodule {
                if (!path.empty() && (path.back() != L'\\'))
                {
                    path += L'\\';
                }
                path += c_resourceDllName;

                const auto attributes{ ::GetFileAttributesW(path.c_str()) };
                if ((attributes == INVALID_FILE_ATTRIBUTES) || WI_IsFlagSet(attributes, FILE_ATTRIBUTE_DIRECTORY))
                {
                    return {};
                }
                wil::unique_hmodule module{ ::LoadLibraryExW(path.c_str(), nullptr, 0) };
                if (!module)
                {
                    lastError = ::GetLastError();
                }
                return module;
            } };

            auto loadFromModuleDirectory{ [&](HMODULE moduleToSearch) -> wil::unique_hmodule {
                std::wstring modulePath(MAX_PATH, L'\0');
                for (;;)
                {
                    const auto length{ ::GetModuleFileNameW(moduleToSearch, modulePath.data(), static_cast<DWORD>(modulePath.size())) };
                    if (length == 0)
                    {
                        return {};
                    }
                    if (length < modulePath.size())
                    {
                        modulePath.resize(length);
                        break;
                    }
                    modulePath.resize(modulePath.size() * 2);
                }
                const auto lastPathSeparator{ modulePath.find_last_of(L'\\') };
                if (lastPathSeparator == std::wstring::npos)
                {
                    return {};
                }
                modulePath.resize(lastPathSeparator);
                return loadFromDirectory(std::move(modulePath));
            } };

            HMODULE thisModule{};
            if (::GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                                     reinterpret_cast<PCWSTR>(&LoadResourceModule), &thisModule))
            {
                if (auto module{ loadFromModuleDirectory(thisModule) })
                {
                    return module;
                }
            }

            // PACKAGE_FILTER_DYNAMIC is required to include packages added via Dynamic Dependencies (e.g. the Bootstrapper).
            const UINT32 c_filter{ PACKAGE_FILTER_HEAD | PACKAGE_FILTER_DIRECT | PACKAGE_FILTER_STATIC | PACKAGE_FILTER_DYNAMIC | PACKAGE_INFORMATION_BASIC };
            UINT32 bufferLength{};
            UINT32 count{};
            if (::GetCurrentPackageInfo(c_filter, &bufferLength, nullptr, &count) == ERROR_INSUFFICIENT_BUFFER)
            {
                auto buffer{ std::make_unique<BYTE[]>(bufferLength) };
                if (::GetCurrentPackageInfo(c_filter, &bufferLength, buffer.get(), &count) == ERROR_SUCCESS)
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

        static wil::unique_hmodule LoadResourceModule()
        {
            wil::unique_hmodule resourceDllHandle{ details::LoadResourceModule() };
            LOG_LAST_ERROR_IF_NULL_MSG(resourceDllHandle, "Unable to load resource dll. %ls", L"Microsoft.WindowsAppRuntime.Insights.Resource.dll");
            return resourceDllHandle;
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
