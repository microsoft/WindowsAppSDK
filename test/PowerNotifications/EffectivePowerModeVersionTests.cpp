// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#include "pch.h"
#include "../../dev/PowerNotifications/EffectivePowerModeVersion.h"

namespace Test::PowerNotifications
{
    namespace Impl = winrt::Microsoft::Windows::System::Power::implementation;

    class EffectivePowerModeVersionTests
    {
    public:
        TEST_CLASS(EffectivePowerModeVersionTests);

        TEST_METHOD(UnsupportedV2UsesV1OnFirstCall)
        {
            std::atomic<ULONG> version{};
            unsigned registrations{}, unregistrations{};
            const auto registerListener{ [&](ULONG requested, EFFECTIVE_POWER_MODE_CALLBACK, void*, void** handle) -> HRESULT
            {
                VERIFY_ARE_EQUAL(ULONG{ EFFECTIVE_POWER_MODE_V2 }, requested);
                ++registrations;
                *handle = nullptr;
                return E_INVALIDARG;
            } };
            const auto unregisterListener{ [&](void*) -> HRESULT { ++unregistrations; return E_INVALIDARG; } };
            VERIFY_ARE_EQUAL(ULONG{ EFFECTIVE_POWER_MODE_V1 }, Impl::GetEffectivePowerModeVersion(version, registerListener, unregisterListener));
            VERIFY_ARE_EQUAL(ULONG{ EFFECTIVE_POWER_MODE_V1 }, Impl::GetEffectivePowerModeVersion(version, registerListener, unregisterListener));
            VERIFY_ARE_EQUAL(1u, registrations);
            VERIFY_ARE_EQUAL(0u, unregistrations);
        }

        TEST_METHOD(SupportedV2ReleasesProbeBeforeCaching)
        {
            std::atomic<ULONG> version{};
            unsigned registrations{}, unregistrations{};
            const auto handle{ reinterpret_cast<void*>(static_cast<ULONG_PTR>(0x1234)) };
            const auto registerListener{ [&](ULONG, EFFECTIVE_POWER_MODE_CALLBACK, void*, void** result) -> HRESULT
            {
                ++registrations;
                *result = handle;
                return S_OK;
            } };
            const auto unregisterListener{ [&](void* value) -> HRESULT
            {
                VERIFY_ARE_EQUAL(handle, value);
                VERIFY_ARE_EQUAL(0ul, version.load());
                ++unregistrations;
                return S_OK;
            } };
            VERIFY_ARE_EQUAL(ULONG{ EFFECTIVE_POWER_MODE_V2 }, Impl::GetEffectivePowerModeVersion(version, registerListener, unregisterListener));
            VERIFY_ARE_EQUAL(ULONG{ EFFECTIVE_POWER_MODE_V2 }, Impl::GetEffectivePowerModeVersion(version, registerListener, unregisterListener));
            VERIFY_ARE_EQUAL(1u, registrations);
            VERIFY_ARE_EQUAL(1u, unregistrations);
        }

        TEST_METHOD(FailedProbeDoesNotUnregisterOutput)
        {
            std::atomic<ULONG> version{};
            unsigned unregistrations{};
            const auto registerListener{ [](ULONG, EFFECTIVE_POWER_MODE_CALLBACK, void*, void** result) -> HRESULT
            {
                *result = reinterpret_cast<void*>(static_cast<ULONG_PTR>(0x1234));
                return E_INVALIDARG;
            } };
            const auto unregisterListener{ [&](void*) -> HRESULT { ++unregistrations; return E_FAIL; } };
            VERIFY_ARE_EQUAL(ULONG{ EFFECTIVE_POWER_MODE_V1 }, Impl::GetEffectivePowerModeVersion(version, registerListener, unregisterListener));
            VERIFY_ARE_EQUAL(0u, unregistrations);
        }

        TEST_METHOD(CleanupFailureDoesNotCacheVersion)
        {
            std::atomic<ULONG> version{};
            const auto handle{ reinterpret_cast<void*>(static_cast<ULONG_PTR>(0x1234)) };
            const auto registerListener{ [&](ULONG, EFFECTIVE_POWER_MODE_CALLBACK, void*, void** result) -> HRESULT
            {
                *result = handle;
                return S_OK;
            } };
            const auto unregisterListener{ [&](void* value) -> HRESULT
            {
                VERIFY_ARE_EQUAL(handle, value);
                return E_ACCESSDENIED;
            } };
            try
            {
                Impl::GetEffectivePowerModeVersion(version, registerListener, unregisterListener);
                VERIFY_FAIL(L"Expected probe cleanup failure");
            }
            catch (const wil::ResultException& error)
            {
                VERIFY_ARE_EQUAL(E_ACCESSDENIED, error.GetErrorCode());
            }
            VERIFY_ARE_EQUAL(0ul, version.load());
        }
    };
}
