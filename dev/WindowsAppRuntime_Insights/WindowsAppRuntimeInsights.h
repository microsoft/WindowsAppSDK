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
#include <strsafe.h>
#include <string>
#include <appmodel.h>
    namespace Microsoft::WindowsAppRuntime::Insights
    {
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
            constexpr PCWSTR c_resourceDllName{ L"Microsoft.WindowsAppRuntime.Insights.Resource.dll" };
            // This header is inlined into every component that emits telemetry. Resolve the module
            // containing this implementation rather than assuming Microsoft.WindowsAppRuntime.dll
            // is already loaded (Bootstrap emits telemetry before it loads that DLL).
            HMODULE module{};
            if (!::GetModuleHandleExW(
                GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                reinterpret_cast<PCWSTR>(&LoadResourceModule),
                &module))
            {
                LOG_LAST_ERROR_IF_MSG(true, "Unable to get the telemetry module");
                return {};
            }

            // This is a public header used in TraceLogging call sites, including noexcept paths.
            // Keep the path calculation non-throwing and leave telemetry fields empty on failure.
            WCHAR resourceDllPath[32768]{};
            const auto resourceDllPathLength{ ::GetModuleFileNameW(module, resourceDllPath, ARRAYSIZE(resourceDllPath)) };
            if (resourceDllPathLength == 0)
            {
                LOG_LAST_ERROR_IF_MSG(true, "Unable to get the telemetry module path");
                return {};
            }
            if (resourceDllPathLength == ARRAYSIZE(resourceDllPath))
            {
                LOG_HR_MSG(HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER), "Telemetry module path is too long");
                return {};
            }

            auto filename{ ::wcsrchr(resourceDllPath, L'\\') };
            if (!filename)
            {
                LOG_HR_MSG(E_UNEXPECTED, "Unable to determine resource dll path");
                return {};
            }

            const auto remaining{ ARRAYSIZE(resourceDllPath) - static_cast<size_t>((filename - resourceDllPath) + 1) };
            const auto hr{ ::StringCchCopyW(filename + 1, remaining, c_resourceDllName) };
            if (FAILED(hr))
            {
                LOG_HR_MSG(hr, "Unable to construct resource dll path");
                return {};
            }

            wil::unique_hmodule resourceDllHandle(::LoadLibraryExW(
                resourceDllPath,
                nullptr,
                LOAD_LIBRARY_AS_IMAGE_RESOURCE | LOAD_LIBRARY_AS_DATAFILE));
            LOG_LAST_ERROR_IF_NULL_MSG(resourceDllHandle, "Unable to load resource dll. %ls", resourceDllPath);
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
