// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#pragma once

#include <Windows.h>
#include <winrt/Microsoft.Windows.System.Power.h>

namespace winrt::Microsoft::Windows::System::Power::implementation
{
    inline UserPresenceStatus UserPresenceStatusFromNative(DWORD userPresenceStatus) noexcept
    {
        // Native PowerUserInactive has no separate public enum value.
        return userPresenceStatus == PowerUserPresent ? UserPresenceStatus::Present : UserPresenceStatus::Absent;
    }
}
