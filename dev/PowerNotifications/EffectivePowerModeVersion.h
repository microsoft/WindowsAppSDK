// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#pragma once

#include <Windows.h>
#include <powersetting.h>
#include <atomic>
#include <wil/result.h>

namespace winrt::Microsoft::Windows::System::Power::implementation
{
    template <typename TRegister, typename TUnregister>
    ULONG GetEffectivePowerModeVersion(std::atomic<ULONG>& version, TRegister registerListener, TUnregister unregisterListener)
    {
        if (!version)
        {
            void* handle{};
            const auto hr{ registerListener(
                EFFECTIVE_POWER_MODE_V2, [](EFFECTIVE_POWER_MODE, void*) {}, nullptr, &handle) };
            if (SUCCEEDED(hr))
            {
                THROW_IF_FAILED(unregisterListener(handle));
                version = EFFECTIVE_POWER_MODE_V2;
            }
            else
            {
                version = EFFECTIVE_POWER_MODE_V1;
            }
        }
        return version;
    }
}
