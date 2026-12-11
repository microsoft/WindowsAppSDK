// Copyright (c) Microsoft Corporation and Contributors. All rights reserved.
// Licensed under the MIT License. See LICENSE in the project root for license information.
#include "pch.h"
#include "PushNotification-Test-Constants.h"
#include "UnpackagedTests.h"

void UnpackagedTests::ChannelRequestUsingNullRemoteId()
{
    BaseTestSuite::ChannelRequestUsingNullRemoteId();
}

void UnpackagedTests::ChannelRequestUsingRemoteId()
{
    BaseTestSuite::ChannelRequestUsingRemoteId();
}

void UnpackagedTests::ChannelRequestCheckExpirationTime()
{
    BaseTestSuite::ChannelRequestCheckExpirationTime();
}

// Currently failing - https://github.com/microsoft/WindowsAppSDK/issues/2392
void UnpackagedTests::MultipleChannelClose()
{
    BaseTestSuite::MultipleChannelClose();
}

void UnpackagedTests::VerifyRegisterAndUnregister()
{
    BaseTestSuite::VerifyRegisterAndUnregister();
}

void UnpackagedTests::VerifyUnregisterFails()
{
    BaseTestSuite::VerifyUnregisterFails();
}

void UnpackagedTests::VerifyUnregisterAllFails()
{
    BaseTestSuite::VerifyUnregisterAllFails();
}

void UnpackagedTests::VerifyRegisterAndUnregisterAll()
{
    BaseTestSuite::VerifyRegisterAndUnregisterAll();
}

void UnpackagedTests::MultipleRegister()
{
    BaseTestSuite::MultipleRegister();
}

void UnpackagedTests::VerifyMultipleRegisterAndUnregister()
{
    BaseTestSuite::VerifyMultipleRegisterAndUnregister();
}

void UnpackagedTests::VerifyMultipleRegisterAndUnregisterAll()
{
    BaseTestSuite::VerifyMultipleRegisterAndUnregisterAll();
}

void UnpackagedTests::VerifyUnregisterTwice()
{
    BaseTestSuite::VerifyUnregisterTwice();
}

void UnpackagedTests::VerifyUnregisterAllTwice()
{
    BaseTestSuite::VerifyUnregisterAllTwice();
}

void UnpackagedTests::VerifyUnregisterAndUnregisterAll()
{
    BaseTestSuite::VerifyUnregisterAndUnregisterAll();
}

void UnpackagedTests::VerifyForegroundHandlerSucceeds()
{
    BaseTestSuite::VerifyForegroundHandlerSucceeds();
}

void UnpackagedTests::VerifyForegroundHandlerFails()
{
    BaseTestSuite::VerifyForegroundHandlerFails();
}

// PushNotificationsTestApp registers and uninitializes COM without calling Unregister(), so COM's final
// CoUninitialize releases its PushNotificationManager (Bug 54548196).
void UnpackagedTests::VerifyComUninitializeWithoutUnregister()
{
    bool isSelfContained{};
    VERIFY_SUCCEEDED(TestData::TryGetValue(L"SelfContained", isSelfContained));
    if (isSelfContained)
    {
        Log::Result(TestResults::Skipped, L"PushNotificationsTestApp always runs framework-dependent; the SelfContained=false row covers it");
        return;
    }

    WEX::Common::String deploymentDir;
    VERIFY_SUCCEEDED(RuntimeParameters::TryGetValue(L"TestDeploymentDir", deploymentDir));
    const auto testApp{ std::filesystem::path{ static_cast<PCWSTR>(deploymentDir) } / L"PushNotificationsTestApp.exe" };
    std::wstring commandLine{ L"\"" + testApp.native() + L"\" RegisterAndUninitializeCom" };

    STARTUPINFO startupInfo{ sizeof(startupInfo) };
    wil::unique_process_information processInfo;
    VERIFY_WIN32_BOOL_SUCCEEDED(CreateProcess(nullptr, commandLine.data(), nullptr, nullptr, FALSE, 0, nullptr, nullptr, &startupInfo, &processInfo));
    if (WaitForSingleObject(processInfo.hProcess, static_cast<DWORD>(std::chrono::milliseconds{ c_timeout }.count())) != WAIT_OBJECT_0)
    {
        TerminateProcess(processInfo.hProcess, ERROR_TIMEOUT);
        VERIFY_FAIL(L"PushNotificationsTestApp.exe did not exit");
    }

    DWORD exitCode{};
    VERIFY_WIN32_BOOL_SUCCEEDED(GetExitCodeProcess(processInfo.hProcess, &exitCode));
    VERIFY_ARE_EQUAL(exitCode, 0u);
}
