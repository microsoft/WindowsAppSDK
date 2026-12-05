// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#pragma once

#include <winrt/base.h>

namespace winrt::Microsoft::Windows::System::Power::implementation
{
    template <typename TEvent, typename THandler, typename TRegister>
    event_token AddPowerEventHandler(TEvent& event, const THandler& handler, TRegister registerListener)
    {
        const bool needsRegistration{ !event };
        // Native registration can publish its initial value before returning.
        const auto token{ event.add(handler) };
        if (needsRegistration)
        {
            try
            {
                registerListener();
            }
            catch (...)
            {
                event.remove(token);
                throw;
            }
        }
        return token;
    }
}
