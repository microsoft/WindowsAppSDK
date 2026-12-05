// Copyright (c) Microsoft Corporation and Contributors.
// Licensed under the MIT License.

#include "pch.h"
#include "../../dev/PowerNotifications/PowerEventRegistration.h"

namespace Test::PowerNotifications
{
    using Handler = winrt::Windows::Foundation::EventHandler<winrt::Windows::Foundation::IInspectable>;
    using Event = winrt::event<Handler>;
    namespace Impl = winrt::Microsoft::Windows::System::Power::implementation;

    class PowerEventRegistrationTests
    {
    public:
        TEST_CLASS(PowerEventRegistrationTests);

        TEST_METHOD(InitialNotificationDuringRegistration)
        {
            Event event;
            unsigned notifications{};
            Handler handler{ [&](const auto&, const auto&) { ++notifications; } };
            const auto token{ Impl::AddPowerEventHandler(event, handler, [&] { event(nullptr, nullptr); }) };
            VERIFY_ARE_EQUAL(1u, notifications);
            event.remove(token);
        }

        TEST_METHOD(FailedRegistrationRemovesHandler)
        {
            Event event;
            unsigned notifications{};
            Handler handler{ [&](const auto&, const auto&) { ++notifications; } };
            try
            {
                Impl::AddPowerEventHandler(event, handler, [] { winrt::throw_hresult(E_ACCESSDENIED); });
                VERIFY_FAIL(L"Expected registration failure");
            }
            catch (const winrt::hresult_error& error)
            {
                VERIFY_ARE_EQUAL(E_ACCESSDENIED, error.code());
            }
            VERIFY_IS_FALSE(static_cast<bool>(event));
            const auto token{ Impl::AddPowerEventHandler(event, handler, [&] { event(nullptr, nullptr); }) };
            VERIFY_ARE_EQUAL(1u, notifications);
            event.remove(token);
        }

        TEST_METHOD(AdditionalHandlerDoesNotRegisterAgain)
        {
            Event event;
            unsigned registrations{}, firstNotifications{}, secondNotifications{};
            const auto registerListener{ [&] { ++registrations; event(nullptr, nullptr); } };
            Handler first{ [&](const auto&, const auto&) { ++firstNotifications; } };
            Handler second{ [&](const auto&, const auto&) { ++secondNotifications; } };
            const auto firstToken{ Impl::AddPowerEventHandler(event, first, registerListener) };
            const auto secondToken{ Impl::AddPowerEventHandler(event, second, registerListener) };
            VERIFY_ARE_EQUAL(1u, registrations);
            event(nullptr, nullptr);
            VERIFY_ARE_EQUAL(2u, firstNotifications);
            VERIFY_ARE_EQUAL(1u, secondNotifications);
            event.remove(firstToken);
            event.remove(secondToken);
        }

        TEST_METHOD(ResubscriptionReceivesInitialNotification)
        {
            Event event;
            unsigned registrations{}, notifications{};
            Handler handler{ [&](const auto&, const auto&) { ++notifications; } };
            const auto registerListener{ [&] { ++registrations; event(nullptr, nullptr); } };
            for (unsigned iteration{}; iteration != 2; ++iteration)
            {
                const auto token{ Impl::AddPowerEventHandler(event, handler, registerListener) };
                event.remove(token);
            }
            VERIFY_ARE_EQUAL(2u, registrations);
            VERIFY_ARE_EQUAL(2u, notifications);
        }
    };
}
