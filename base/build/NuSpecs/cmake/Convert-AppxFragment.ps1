# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$InputPath, [Parameter(Mandatory)][string]$OutputPath)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$inputDocument = [System.Xml.XmlDocument]::new()
$inputDocument.XmlResolver = $null
$inputDocument.Load($InputPath)
$outputDocument = [System.Xml.XmlDocument]::new()
$assembly = $outputDocument.CreateElement('assembly', 'urn:schemas-microsoft-com:asm.v1')
$assembly.SetAttribute('manifestVersion', '1.0')
$null = $outputDocument.AppendChild($assembly)
foreach ($server in $inputDocument.SelectNodes("//*[local-name()='InProcessServer']")) {
    $file = $outputDocument.CreateElement('file', $assembly.NamespaceURI)
    $file.SetAttribute('name', $server.SelectSingleNode("*[local-name()='Path']").InnerText)
    foreach ($class in $server.SelectNodes("*[local-name()='ActivatableClass']")) {
        $activation = $outputDocument.CreateElement('activatableClass', 'urn:schemas-microsoft-com:winrt.v1')
        $activation.SetAttribute('name', $class.GetAttribute('ActivatableClassId'))
        $activation.SetAttribute('threadingModel', $class.GetAttribute('ThreadingModel'))
        $null = $file.AppendChild($activation)
    }
    $null = $assembly.AppendChild($file)
}
$null = New-Item -ItemType Directory -Path (Split-Path -Parent $OutputPath) -Force
$outputDocument.Save($OutputPath)
