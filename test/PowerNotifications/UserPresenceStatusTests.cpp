// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#include "pch.h"
#include "../../dev/PowerNotifications/UserPresenceStatus.h"

using namespace winrt::Microsoft::Windows::System::Power;

namespace Test::PowerNotifications
{
    class UserPresenceStatusTests
    {
    public:
        TEST_CLASS(UserPresenceStatusTests);

        TEST_METHOD(Present)
        {
            VERIFY_ARE_EQUAL(implementation::UserPresenceStatusFromNative(PowerUserPresent), UserPresenceStatus::Present);
        }

        TEST_METHOD(NotPresent)
        {
            VERIFY_ARE_EQUAL(implementation::UserPresenceStatusFromNative(PowerUserNotPresent), UserPresenceStatus::Absent);
        }

        TEST_METHOD(Inactive)
        {
            VERIFY_ARE_EQUAL(implementation::UserPresenceStatusFromNative(PowerUserInactive), UserPresenceStatus::Absent);
        }
    };
}
