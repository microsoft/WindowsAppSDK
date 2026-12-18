// Copyright (c) Microsoft Corporation.
// Licensed under the MIT License.
using System;
using System.Diagnostics;
using System.Linq;
using System.Runtime.InteropServices;
using Microsoft.Windows.ApplicationModel.DynamicDependency;
using Microsoft.Windows.ApplicationModel.WindowsAppRuntime;

internal static class Program
{
    private static int Main(string[] args)
    {
        var options = new AddPackageDependencyOptions();
        if (options.Rank != PackageDependencyRank.Default)
        {
            throw new InvalidOperationException("The Base activation factory returned incorrect dependency options.");
        }
        var compatibility = new RuntimeCompatibilityOptions();
        _ = compatibility.DisabledChanges.Count;
        if (args.Contains("--compatibility-initialized", StringComparer.Ordinal))
        {
            try
            {
                compatibility.Apply();
                throw new InvalidOperationException("Compatibility auto-initialization did not run before Main.");
            }
            catch (Exception exception) when (exception.HResult == unchecked((int)0x8000000D))
            {
            }
            compatibility.PatchLevel1 = new WindowsAppRuntimeVersion(2, 7, 3);
        }
        compatibility.Apply();
        if (ReleaseInfo.Major == 0 || string.IsNullOrEmpty(RuntimeInfo.AsString))
        {
            throw new InvalidOperationException("The standalone Base runtime did not provide version information.");
        }
        var modules = Process.GetCurrentProcess().Modules.Cast<ProcessModule>().Select(module => module.ModuleName).ToArray();
        if (!modules.Contains("Microsoft.WindowsAppRuntime.dll", StringComparer.OrdinalIgnoreCase) ||
            modules.Any(name => name.Equals("Microsoft.WindowsAppRuntime.Foundation.dll", StringComparison.OrdinalIgnoreCase) ||
                name.Contains("InteractiveExperiences", StringComparison.OrdinalIgnoreCase)))
        {
            throw new InvalidOperationException("Base-only startup loaded a missing or ordinary Foundation runtime.");
        }
        bool foundationAvailable = args.Contains("--foundation-compatibility", StringComparer.Ordinal);
        const string ordinaryClass = "Microsoft.Windows.Foundation.DecimalHelper";
        Marshal.ThrowExceptionForHR(WindowsCreateString(ordinaryClass, ordinaryClass.Length, out var className));
        try
        {
            int result = DllGetActivationFactory(className, out var factory);
            if (foundationAvailable)
            {
                Marshal.ThrowExceptionForHR(result);
                if (factory == IntPtr.Zero)
                {
                    throw new InvalidOperationException("Legacy Foundation activation returned no factory.");
                }
                Marshal.Release(factory);
                if (!Process.GetCurrentProcess().Modules.Cast<ProcessModule>().Any(module =>
                    module.ModuleName.Equals("Microsoft.WindowsAppRuntime.Foundation.dll", StringComparison.OrdinalIgnoreCase)))
                {
                    throw new InvalidOperationException("Legacy activation did not load the ordinary Foundation runtime.");
                }
            }
            else if (result != unchecked((int)0x80040111) || factory != IntPtr.Zero)
            {
                throw new InvalidOperationException($"Base unexpectedly provided an ordinary API: 0x{result:X8}.");
            }
        }
        finally
        {
            Marshal.ThrowExceptionForHR(WindowsDeleteString(className));
        }
        Console.WriteLine("Base-only startup, dynamic-dependency activation and compatibility activation passed.");
        if (foundationAvailable) { Console.WriteLine("Legacy activation forwarded from Base to the Foundation feature DLL."); }
        return 0;
    }

    [DllImport("combase.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    private static extern int WindowsCreateString(string source, int length, out IntPtr value);

    [DllImport("combase.dll", ExactSpelling = true)]
    private static extern int WindowsDeleteString(IntPtr value);

    [DllImport("Microsoft.WindowsAppRuntime.dll", ExactSpelling = true)]
    private static extern int DllGetActivationFactory(IntPtr className, out IntPtr factory);
}
