# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$PackagePath
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$PackagePath = (Resolve-Path -LiteralPath $PackagePath).ProviderPath
$archive = [System.IO.Compression.ZipFile]::OpenRead($PackagePath)
try {
    $paths = @($archive.Entries | ForEach-Object { $_.FullName.Replace('\', '/') })
    foreach ($path in $paths) {
        if ($path -match '\.pdb$' -or $path -match 'TransportPackage') {
            throw "Component package contains retired transport assets or symbols: $path"
        }
    }
    $nuspec = @($archive.Entries | Where-Object { $_.FullName -match '^[^/\\]+\.nuspec$' })
    if ($nuspec.Count -ne 1) { throw 'Expected exactly one component nuspec.' }
    $reader = [System.IO.StreamReader]::new($nuspec[0].Open())
    try { [xml]$metadata = $reader.ReadToEnd() } finally { $reader.Dispose() }
    $id = $metadata.package.metadata.id
    switch ($id) {
        'Microsoft.WindowsAppSDK.Base' {
            $runtime = 'Microsoft.WindowsAppRuntime.dll'
            $helpers = @('DeploymentAgent', 'DynamicDependency.DataStore', 'DynamicDependency.DataStore.ProxyStub',
                'DynamicDependencyLifetimeManager', 'DynamicDependencyLifetimeManager.ProxyStub', 'DynamicDependencyLifetimeManagerShadow')
        }
        'Microsoft.WindowsAppSDK.Foundation' {
            $runtime = 'Microsoft.WindowsAppRuntime.Foundation.dll'
            $helpers = @('PushNotificationsLongRunningTask', 'PushNotificationsLongRunningTask.StartupTask')
        }
        default { throw "Unexpected component package: $id" }
    }
    $architectures = @($paths | ForEach-Object {
        if ($_ -match "^runtimes-framework/win-([^/]+)/native/$([regex]::Escape($runtime))$") { $Matches[1] }
    })
    if (!$architectures.Count) { throw "Missing $id runtime payload." }
    foreach ($architecture in $architectures) {
        foreach ($helper in $helpers) {
            $extension = if ($helper.EndsWith('.ProxyStub')) { 'dll' } else { 'exe' }
            $expected = "tools/framework/win-$architecture/$helper/$helper.$extension"
            if ($expected -notin $paths) { throw "Missing runtime assembly helper: $expected" }
        }
    }
    Write-Output "PASS: $id component contains runtime assembly helpers and no transport assets or PDBs."
} finally {
    $archive.Dispose()
}
