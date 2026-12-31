# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$tokens = $null
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile(
    (Join-Path $PSScriptRoot '..\BuildAll.ps1'), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw "BuildAll.ps1 parse errors: $errors" }
$definition = $ast.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Resolve-VersionExpression'
}, $true)
if (!$definition) { throw 'Package version resolver was not found.' }
. ([scriptblock]::Create($definition.Extent.Text))

$script:msbuildProps = @{ Alias = '$(Middle)'; Middle = '$(Leaf)'; Leaf = '2.7.3-review.1' }
foreach ($inputVersion in @('2.7.3-review.1', '$(Leaf)', '$(Alias)')) {
    if ((Resolve-VersionExpression $inputVersion) -ne '2.7.3-review.1') {
        throw "Incorrect resolved version: $inputVersion"
    }
}
foreach ($case in @(
        @{ Properties = @{}; Input = '$(Missing)'; Error = 'was not found' },
        @{ Properties = @{ A = '$(A)' }; Input = '$(A)'; Error = 'Cyclic' },
        @{ Properties = @{ A = '$(B)'; B = '$(A)' }; Input = '$(A)'; Error = 'Cyclic' },
        @{ Properties = @{ A = '$(A).suffix' }; Input = '$(A)'; Error = 'Cyclic' })) {
    $script:msbuildProps = $case.Properties
    $caught = $null
    try { $null = Resolve-VersionExpression $case.Input } catch { $caught = $_ }
    if (!$caught -or $caught.Exception.Message -notmatch $case.Error) {
        throw "Expected '$($case.Error)' diagnostic for $($case.Input)."
    }
}
Write-Output 'PASS: literal and nested package versions, missing properties, direct/indirect/growing cycles'
