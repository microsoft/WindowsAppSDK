// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#include <Windows.h>
#include <unknwn.h>
#include <algorithm>
#include <array>
#include <cstdio>
#include <cstdlib>
#include <cwchar>
#include <mutex>
#include <set>
#include <string>
#include <string_view>
#include <thread>
#include <LogController.h>
#include <Log.h>
#include <wil/cppwinrt.h>
#include <wil/resource.h>
#include <wil/result_macros.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Microsoft.Windows.Storage.h>

namespace Storage = winrt::Microsoft::Windows::Storage;

namespace
{
    constexpr PCWSTR c_resourcePublisher{ L"TestApplicationDataContext_ResourcePublisher" };
    constexpr PCWSTR c_resourceProduct{ L"ResourceProduct" };
    constexpr PCWSTR c_apiPublisher{ L"TestApplicationDataContext_ApiPublisher" };
    constexpr PCWSTR c_apiProduct{ L"ApiProduct" };
    constexpr HRESULT c_alreadyAssigned{ HRESULT_FROM_WIN32(ERROR_ALREADY_ASSIGNED) };

    void __stdcall LogFailure(wil::FailureInfo const& failure) noexcept
    {
        wchar_t message[2048]{};
        const auto hr{ wil::GetFailureLogString(message, ARRAYSIZE(message), failure) };
        if (SUCCEEDED(hr))
        {
            WEX::Logging::Log::Comment(message);
        }
        else
        {
            WEX::Logging::Log::Comment(WEX::Common::String().Format(L"Error=0x%08X FormatError=0x%08X", failure.hr, hr));
        }
    }

    template <typename Callback>
    void ExpectFailure(HRESULT expected, Callback&& callback)
    {
        HRESULT actual{ S_OK };
        try
        {
            callback();
        }
        catch (...)
        {
            actual = winrt::to_hresult();
        }
        THROW_HR_IF_MSG(E_FAIL, actual != expected, "Expected 0x%08X, got 0x%08X", expected, actual);
    }

    Storage::ApplicationData CheckContext(Storage::IApplicationDataStatics2 const& explicitStatics,
                                         Storage::IApplicationDataStatics3 const& contextStatics,
                                         PCWSTR publisher, PCWSTR product)
    {
        const auto actual{ contextStatics.GetForUnpackaged() };
        const auto expected{ explicitStatics.GetForUnpackaged(publisher, product) };
        THROW_HR_IF_MSG(E_FAIL, actual.LocalPath() != expected.LocalPath(), "Publisher=%ls Product=%ls LocalPath=%ls Expected=%ls",
                        publisher, product, actual.LocalPath().c_str(), expected.LocalPath().c_str());
        THROW_HR_IF_MSG(E_FAIL, actual.TemporaryPath() != expected.TemporaryPath(), "Publisher=%ls Product=%ls TemporaryPath=%ls Expected=%ls",
                        publisher, product, actual.TemporaryPath().c_str(), expected.TemporaryPath().c_str());
        return actual;
    }

    void CheckSetter(Storage::IApplicationDataStatics2 const& explicitStatics,
                     Storage::IApplicationDataStatics3 const& contextStatics)
    {
        constexpr PCWSTR invalidNames[]{ L"", L".", L"..", L"foo/bar", L"foo\\bar", L"foo@bar", L"lpt1", L"lpt1.invalid" };
        for (const auto invalidName : invalidNames)
        {
            ExpectFailure(E_INVALIDARG, [&] { contextStatics.SetContextForUnpackaged(invalidName, c_apiProduct); });
            ExpectFailure(E_INVALIDARG, [&] { contextStatics.SetContextForUnpackaged(c_apiPublisher, invalidName); });
            THROW_HR_IF(E_FAIL, !contextStatics.PublisherContextForUnpackaged().empty());
            THROW_HR_IF(E_FAIL, !contextStatics.ProductContextForUnpackaged().empty());
        }

        contextStatics.SetContextForUnpackaged(c_apiPublisher, c_apiProduct);
        auto first{ CheckContext(explicitStatics, contextStatics, c_apiPublisher, c_apiProduct) };
        auto second{ CheckContext(explicitStatics, contextStatics, c_apiPublisher, c_apiProduct) };
        first.Close();
        THROW_HR_IF(E_FAIL, second.LocalPath().empty());
        contextStatics.SetContextForUnpackaged(c_apiPublisher, c_apiProduct);
        THROW_HR_IF(E_FAIL, contextStatics.PublisherContextForUnpackaged() != c_apiPublisher);
        THROW_HR_IF(E_FAIL, contextStatics.ProductContextForUnpackaged() != c_apiProduct);
        ExpectFailure(c_alreadyAssigned, [&] { contextStatics.SetContextForUnpackaged(L"AnotherPublisher", c_apiProduct); });
        ExpectFailure(c_alreadyAssigned, [&] { contextStatics.SetContextForUnpackaged(c_apiPublisher, L"AnotherProduct"); });
        ExpectFailure(c_alreadyAssigned, [&] { contextStatics.SetContextForUnpackaged(L"AnotherPublisher", L"AnotherProduct"); });
        CheckContext(explicitStatics, contextStatics, c_apiPublisher, c_apiProduct);
    }

    // Settings written through the process context must be visible through the explicit overload.
    void CheckSettings(Storage::IApplicationDataStatics2 const& explicitStatics,
                       Storage::IApplicationDataStatics3 const& contextStatics)
    {
        constexpr PCWSTR containerName{ L"TestApplicationDataContext_Settings" };
        contextStatics.SetContextForUnpackaged(c_apiPublisher, c_apiProduct);
        auto settings{ contextStatics.GetForUnpackaged().LocalSettings() };
        auto deleteContainer{ wil::scope_exit([&]() noexcept { try { settings.DeleteContainer(containerName); } CATCH_LOG(); }) };

        std::array<uint8_t, 8192> record{};
        for (size_t i{}; i < record.size(); ++i)
        {
            record[i] = static_cast<uint8_t>(i);
        }
        settings.CreateContainer(containerName, Storage::ApplicationDataCreateDisposition::Always)
            .Values().Insert(L"Record", winrt::Windows::Foundation::PropertyValue::CreateUInt8Array(record));

        const auto values{ explicitStatics.GetForUnpackaged(c_apiPublisher, c_apiProduct).LocalSettings()
            .CreateContainer(containerName, Storage::ApplicationDataCreateDisposition::Existing).Values() };
        winrt::com_array<uint8_t> actual;
        values.Lookup(L"Record").as<winrt::Windows::Foundation::IPropertyValue>().GetUInt8Array(actual);
        THROW_HR_IF_MSG(E_FAIL, !std::equal(record.begin(), record.end(), actual.begin(), actual.end()),
                        "Size=%u", actual.size());
    }

    void CheckConcurrency(Storage::IApplicationDataStatics2 const& explicitStatics,
                          Storage::IApplicationDataStatics3 const& contextStatics)
    {
        constexpr size_t count{ 8 };
        std::array<winrt::hstring, count> publishers;
        std::array<winrt::hstring, count> products;
        std::array<winrt::hstring, count + 1> paths;
        std::array<HRESULT, count> setterResults{};
        std::array<HRESULT, count * 2> workerResults{};
        std::array<std::thread, count * 2> workers;
        for (size_t i{}; i < count; ++i)
        {
            publishers[i] = L"TestApplicationDataContext_Publisher" + std::to_wstring(i);
            products[i] = L"Product" + std::to_wstring(i);
            paths[i] = explicitStatics.GetForUnpackaged(publishers[i], products[i]).LocalPath();
        }
        paths[count] = explicitStatics.GetForUnpackaged(c_resourcePublisher, c_resourceProduct).LocalPath();
        // Every GetForUnpackaged() locks in a context, so all readers must see the same one.
        std::mutex observedLock;
        std::set<std::wstring> observed;
        const auto checkSnapshot{ [&]
        {
            const auto path{ contextStatics.GetForUnpackaged().LocalPath() };
            bool knownPath{};
            for (const auto& candidate : paths)
            {
                knownPath = knownPath || (path == candidate);
            }
            THROW_HR_IF_MSG(E_FAIL, !knownPath, "Mixed or stale publisher/product context");
            const auto lock{ std::unique_lock<std::mutex>(observedLock) };
            observed.emplace(path.c_str());
        } };

        wil::unique_event start;
        start.create(wil::EventOptions::ManualReset);
        auto joinWorkers{ wil::scope_exit([&]
        {
            start.SetEvent();
            for (auto& worker : workers)
            {
                if (worker.joinable())
                {
                    worker.join();
                }
            }
        }) };
        for (size_t i{}; i < count; ++i)
        {
            workers[i] = std::thread([&, i]
            {
                try
                {
                    winrt::init_apartment();
                    auto uninitialize{ wil::scope_exit([] { winrt::uninit_apartment(); }) };
                    start.wait();
                    try
                    {
                        contextStatics.SetContextForUnpackaged(publishers[i], products[i]);
                        contextStatics.SetContextForUnpackaged(publishers[i], products[i]);
                    }
                    catch (...)
                    {
                        setterResults[i] = winrt::to_hresult();
                    }
                    for (size_t read{}; read < 16; ++read)
                    {
                        checkSnapshot();
                    }
                }
                catch (...)
                {
                    workerResults[i] = winrt::to_hresult();
                }
            });
            workers[count + i] = std::thread([&, i]
            {
                try
                {
                    winrt::init_apartment();
                    auto uninitialize{ wil::scope_exit([] { winrt::uninit_apartment(); }) };
                    start.wait();
                    for (size_t read{}; read < 64; ++read)
                    {
                        checkSnapshot();
                    }
                }
                catch (...)
                {
                    workerResults[count + i] = winrt::to_hresult();
                }
            });
        }
        start.SetEvent();
        joinWorkers.reset();

        size_t winners{};
        for (size_t i{}; i < count; ++i)
        {
            THROW_IF_FAILED(workerResults[i]);
            THROW_IF_FAILED(workerResults[count + i]);
            if (setterResults[i] == S_OK)
            {
                ++winners;
                CheckContext(explicitStatics, contextStatics, publishers[i].c_str(), products[i].c_str());
            }
            else
            {
                THROW_HR_IF(E_FAIL, setterResults[i] != c_alreadyAssigned);
            }
        }
        THROW_HR_IF_MSG(E_FAIL, winners > 1, "Winners=%zu", winners);
        if (winners == 0)
        {
            // A reader locked in the resource context before any setter ran.
            CheckContext(explicitStatics, contextStatics, c_resourcePublisher, c_resourceProduct);
        }
        const auto finalPath{ contextStatics.GetForUnpackaged().LocalPath() };
        THROW_HR_IF_MSG(E_FAIL, (observed.size() != 1) || (*observed.begin() != finalPath.c_str()),
                        "Observed=%zu distinct contexts", observed.size());
    }
}

int __cdecl wmain(int argc, wchar_t* argv[])
{
    if (argc != 5)
    {
        std::fwprintf(stderr, L"Expected scenario, runtime, HRESULT, and TAEF connection data; argc=%d\n", argc);
        return static_cast<int>(E_INVALIDARG);
    }
    // Like URFW_ExeUsingWinAppSDK, publish remote connection data in <executable-name>_cmd.
    // WEX reads this variable during initialization; InitializeLogging's string argument
    // is a log name, not connection data.
    const auto loggerCommand{ WEX::Common::String(WEX::Logging::c_szWexLoggerRemoteConnectionData).Append(argv[4]) };
    if (!::SetEnvironmentVariableW(L"ApplicationDataContextTestApp_cmd", loggerCommand))
    {
        const auto error{ ::GetLastError() };
        std::fwprintf(stderr, L"TAEF logging environment setup failed: %lu\n", error);
        return static_cast<int>(HRESULT_FROM_WIN32(error));
    }
    const auto loggingResult{ WEX::Logging::LogController::InitializeLogging(argv[4]) };
    if (FAILED(loggingResult))
    {
        std::fwprintf(stderr, L"TAEF logging initialization failed: 0x%08X\n", static_cast<unsigned int>(loggingResult));
        return static_cast<int>(loggingResult);
    }
    auto finalizeLogging{ wil::scope_exit([]
    {
        LOG_IF_FAILED(WEX::Logging::LogController::FinalizeLogging());
        wil::SetResultLoggingCallback(nullptr);
    }) };
    wil::SetResultLoggingCallback(LogFailure);

    try
    {
        WEX::Logging::Log::Comment(WEX::Common::String().Format(L"ApplicationData context scenario: %s", argv[1]));
        winrt::init_apartment();
        auto uninitialize{ wil::scope_exit([] { winrt::uninit_apartment(); }) };
        wil::unique_hmodule module{ ::LoadLibraryExW(argv[2], nullptr, LOAD_WITH_ALTERED_SEARCH_PATH) };
        THROW_LAST_ERROR_IF_MSG(!module, "%ls", argv[2]);
        using GetFactory = HRESULT(__stdcall*)(HSTRING, void**);
        const auto getFactory{ reinterpret_cast<GetFactory>(::GetProcAddress(module.get(), "DllGetActivationFactory")) };
        THROW_LAST_ERROR_IF_MSG(!getFactory, "%ls DllGetActivationFactory", argv[2]);
        winrt::Windows::Foundation::IActivationFactory factory{ nullptr };
        const winrt::hstring className{ L"Microsoft.Windows.Storage.ApplicationData" };
        winrt::check_hresult(getFactory(static_cast<HSTRING>(winrt::get_abi(className)), winrt::put_abi(factory)));
        auto explicitStatics{ factory.as<Storage::IApplicationDataStatics2>() };
        const std::wstring_view scenario{ argv[1] };
        if (scenario == L"disabled")
        {
            ExpectFailure(E_NOINTERFACE, [&] { factory.as<Storage::IApplicationDataStatics3>(); });
            const auto independent{ explicitStatics.GetForUnpackaged(c_apiPublisher, c_apiProduct) };
            THROW_HR_IF(E_FAIL, independent.LocalPath().empty());
            return 0;
        }
        auto contextStatics{ factory.as<Storage::IApplicationDataStatics3>() };
        THROW_HR_IF(E_FAIL, !contextStatics.PublisherContextForUnpackaged().empty());
        THROW_HR_IF(E_FAIL, !contextStatics.ProductContextForUnpackaged().empty());

        if ((scenario == L"resources") || (scenario == L"publisher-prefix") || (scenario == L"product-prefix"))
        {
            // GetForUnpackaged() locks in the resource context for the rest of the process.
            const PCWSTR resourcePublisher{ scenario == L"publisher-prefix" ? L"Good" : c_resourcePublisher };
            const PCWSTR resourceProduct{ scenario == L"product-prefix" ? L"Good" : c_resourceProduct };
            explicitStatics.GetForUnpackaged(c_apiPublisher, c_apiProduct);
            const auto before{ CheckContext(explicitStatics, contextStatics, resourcePublisher, resourceProduct).LocalPath() };
            THROW_HR_IF(E_FAIL, contextStatics.PublisherContextForUnpackaged() != resourcePublisher);
            THROW_HR_IF(E_FAIL, contextStatics.ProductContextForUnpackaged() != resourceProduct);
            contextStatics.SetContextForUnpackaged(resourcePublisher, resourceProduct);
            contextStatics.SetContextForUnpackaged();
            ExpectFailure(c_alreadyAssigned, [&] { contextStatics.SetContextForUnpackaged(c_apiPublisher, c_apiProduct); });
            ExpectFailure(c_alreadyAssigned, [&] { contextStatics.SetContextForUnpackaged(resourcePublisher, c_apiProduct); });
            const auto after{ CheckContext(explicitStatics, contextStatics, resourcePublisher, resourceProduct).LocalPath() };
            THROW_HR_IF(E_FAIL, after != before);
            THROW_HR_IF(E_FAIL, contextStatics.PublisherContextForUnpackaged() != resourcePublisher);
            THROW_HR_IF(E_FAIL, contextStatics.ProductContextForUnpackaged() != resourceProduct);
        }
        else if (scenario == L"resource-set")
        {
            contextStatics.SetContextForUnpackaged();
            contextStatics.SetContextForUnpackaged();
            contextStatics.SetContextForUnpackaged(c_resourcePublisher, c_resourceProduct);
            THROW_HR_IF(E_FAIL, contextStatics.PublisherContextForUnpackaged() != c_resourcePublisher);
            THROW_HR_IF(E_FAIL, contextStatics.ProductContextForUnpackaged() != c_resourceProduct);
            ExpectFailure(c_alreadyAssigned, [&] { contextStatics.SetContextForUnpackaged(c_apiPublisher, c_apiProduct); });
            CheckContext(explicitStatics, contextStatics, c_resourcePublisher, c_resourceProduct);
        }
        else if (scenario == L"setter")
        {
            CheckSetter(explicitStatics, contextStatics);
        }
        else if (scenario == L"late-set")
        {
            // A Set after GetForUnpackaged() locked in the resource context can't change it.
            const auto priorPath{ CheckContext(explicitStatics, contextStatics, c_resourcePublisher, c_resourceProduct).LocalPath() };
            ExpectFailure(c_alreadyAssigned, [&] { contextStatics.SetContextForUnpackaged(c_apiPublisher, c_apiProduct); });
            contextStatics.SetContextForUnpackaged();
            const auto path{ CheckContext(explicitStatics, contextStatics, c_resourcePublisher, c_resourceProduct).LocalPath() };
            THROW_HR_IF(E_FAIL, path != priorPath);
        }
        else if (scenario == L"failure")
        {
            const auto expected{ static_cast<HRESULT>(std::wcstoul(argv[3], nullptr, 16)) };
            explicitStatics.GetForUnpackaged(c_apiPublisher, c_apiProduct);
            ExpectFailure(expected, [&] { contextStatics.GetForUnpackaged(); });
            ExpectFailure(expected, [&] { contextStatics.SetContextForUnpackaged(); });
            THROW_HR_IF(E_FAIL, !contextStatics.PublisherContextForUnpackaged().empty());
            THROW_HR_IF(E_FAIL, !contextStatics.ProductContextForUnpackaged().empty());
            contextStatics.SetContextForUnpackaged(c_apiPublisher, c_apiProduct);
            CheckContext(explicitStatics, contextStatics, c_apiPublisher, c_apiProduct);
        }
        else if (scenario == L"settings")
        {
            CheckSettings(explicitStatics, contextStatics);
        }
        else if (scenario == L"concurrent")
        {
            CheckConcurrency(explicitStatics, contextStatics);
        }
        else if (scenario == L"lifetime")
        {
            contextStatics.SetContextForUnpackaged(c_apiPublisher, c_apiProduct);
            contextStatics = nullptr;
            explicitStatics = nullptr;
            factory = nullptr;
            winrt::clear_factory_cache();
            using CanUnload = HRESULT(__stdcall*)();
            const auto canUnload{ reinterpret_cast<CanUnload>(::GetProcAddress(module.get(), "DllCanUnloadNow")) };
            THROW_LAST_ERROR_IF_MSG(!canUnload, "%ls DllCanUnloadNow", argv[2]);
            THROW_HR_IF_MSG(E_FAIL, canUnload() != S_FALSE, "Context must retain the runtime module");
            winrt::check_hresult(getFactory(static_cast<HSTRING>(winrt::get_abi(className)), winrt::put_abi(factory)));
            CheckContext(factory.as<Storage::IApplicationDataStatics2>(), factory.as<Storage::IApplicationDataStatics3>(),
                         c_apiPublisher, c_apiProduct);
        }
        else
        {
            THROW_HR_MSG(E_INVALIDARG, "%ls", argv[1]);
        }
        return 0;
    }
    catch (...)
    {
        const winrt::hresult_error error{ winrt::to_hresult(), winrt::take_ownership_from_abi };
        WEX::Logging::Log::Error(WEX::Common::String().Format(L"ApplicationData context scenario failed: 0x%08X %s",
            static_cast<unsigned int>(error.code()), error.message().c_str()));
        return static_cast<int>(error.code());
    }
}
