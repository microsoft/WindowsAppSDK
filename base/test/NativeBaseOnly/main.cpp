// Copyright (c) Microsoft Corporation.
// Licensed under the MIT License.
#include <windows.h>
#include <iostream>
#include <string_view>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Microsoft.Windows.ApplicationModel.DynamicDependency.h>
#include <winrt/Microsoft.Windows.ApplicationModel.WindowsAppRuntime.h>

int main(int argc, char** argv)
{
    try
    {
        winrt::init_apartment();
        winrt::Microsoft::Windows::ApplicationModel::DynamicDependency::AddPackageDependencyOptions options;
        if (options.Rank() != winrt::Microsoft::Windows::ApplicationModel::DynamicDependency::PackageDependencyRank::Default())
        {
            return 1;
        }
        winrt::Microsoft::Windows::ApplicationModel::WindowsAppRuntime::RuntimeCompatibilityOptions compatibility;
        if (argc > 1 && std::string_view{ argv[1] } == "--compatibility-initialized")
        {
            try
            {
                compatibility.Apply();
                return 4;
            }
            catch (winrt::hresult_illegal_state_change const&)
            {
            }
            compatibility.PatchLevel1({ 2, 7, 3 });
        }
        compatibility.Apply();
        if (winrt::Microsoft::Windows::ApplicationModel::WindowsAppRuntime::ReleaseInfo::Major() == 0 ||
            GetModuleHandleW(L"Microsoft.WindowsAppRuntime.Foundation.dll") ||
            GetModuleHandleW(L"Microsoft.UI.Windowing.Core.dll"))
        {
            return 2;
        }
        std::cout << "PASS: native Base-only activation and containment without Foundation/IXP.\n";
        return 0;
    }
    catch (winrt::hresult_error const& error)
    {
        std::wcerr << error.message().c_str() << L"\n";
        return 3;
    }
}
