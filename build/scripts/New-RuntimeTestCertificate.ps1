# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.

<#
.SYNOPSIS
Generates a self-signed test certificate matching a build-selected runtime publisher identity.
.DESCRIPTION
Creates a self-signed code-signing PFX, public CER, and password file under OutputDirectory
for signing local test MSIX packages whose manifests use a non-production runtime publisher.
The temporary key in Cert:\CurrentUser\My is deleted immediately after export.
.PARAMETER Subject
X.500 subject distinguished name matching the package manifest Identity/@Publisher.
.PARAMETER OutputDirectory
Directory receiving the generated certificate files (defaults to <repo>\.user).
.PARAMETER FileBaseName
Base filename without extension (defaults to winappsdk.certificate.runtime-test).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$Subject,

    [string]$OutputDirectory = '',

    [string]$FileBaseName = 'winappsdk.certificate.runtime-test'
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
    $OutputDirectory = Join-Path $repoRoot '.user'
}

if (-not (Test-Path -LiteralPath $OutputDirectory -PathType Container)) {
    $null = New-Item -ItemType Directory -Path $OutputDirectory -Force
}

$cerPath = Join-Path $OutputDirectory "$FileBaseName.cer"
$pfxPath = Join-Path $OutputDirectory "$FileBaseName.pfx"
$pwdPath = Join-Path $OutputDirectory "$FileBaseName.pwd"

$charSet = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@'
$secureSecret = New-Object -TypeName System.Security.SecureString
for ($i = 0; $i -lt 20; $i++) {
    $secureSecret.AppendChar($charSet[(Get-Random -Maximum $charSet.Length)])
}
$secureSecret.MakeReadOnly()

$bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureSecret)
try {
    $secretText = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
    Set-Content -LiteralPath $pwdPath -Value $secretText -Force
}
finally {
    [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
}

$now = Get-Date
$expiration = $now.AddMonths(12)
$friendlyName = "Microsoft.WindowsAppSDK Runtime Test Certificate Create=$now"
$eku = '2.5.29.37={text}1.3.6.1.5.5.7.3.3,1.3.6.1.4.1.311.10.3.13'

$cert = New-SelfSignedCertificate `
    -CertStoreLocation 'Cert:\CurrentUser\My' `
    -NotAfter $expiration `
    -Subject $Subject `
    -FriendlyName $friendlyName `
    -KeyFriendlyName $friendlyName `
    -KeyDescription $friendlyName `
    -TextExtension $eku

$personalCertPath = "Cert:\CurrentUser\My\$($cert.Thumbprint)"
try {
    $null = Export-Certificate -Cert $cert -FilePath $cerPath -Force
    $null = Export-PfxCertificate -Cert $personalCertPath -FilePath $pfxPath -Password $secureSecret
}
finally {
    if (Test-Path -LiteralPath $personalCertPath) {
        Remove-Item -LiteralPath $personalCertPath -DeleteKey
    }
}

foreach ($generatedFile in @($cerPath, $pfxPath, $pwdPath)) {
    if (-not (Test-Path -LiteralPath $generatedFile -PathType Leaf)) {
        throw "Failed to create runtime test certificate artifact: $generatedFile"
    }
}

Write-Output "Created runtime test certificate for '$Subject' at '$pfxPath'"
