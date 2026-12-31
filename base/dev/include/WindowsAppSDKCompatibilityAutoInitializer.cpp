// Copyright (c) Microsoft Corporation.
// Licensed under the MIT License.
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Microsoft.Windows.ApplicationModel.WindowsAppRuntime.h>

namespace Microsoft::Windows::ApplicationModel::WindowsAppRuntime::Compatibility::AutoInitialize
{
    void Initialize()
    {
        using namespace winrt::Microsoft::Windows::ApplicationModel::WindowsAppRuntime;
        RuntimeCompatibilityOptions options;
#ifdef WINDOWSAPPSDK_RUNTIME_PATCHLEVEL1
        options.PatchLevel1({ WINDOWSAPPSDK_RUNTIME_PATCHLEVEL1 });
#endif
#ifdef WINDOWSAPPSDK_RUNTIME_PATCHLEVEL2
        options.PatchLevel2({ WINDOWSAPPSDK_RUNTIME_PATCHLEVEL2 });
#endif
#ifdef WINDOWSAPPSDK_DISABLED_CHANGES
        for (auto change : { WINDOWSAPPSDK_DISABLED_CHANGES })
        {
            options.DisabledChanges().Append(change);
        }
#endif
        options.Apply();
    }
}
