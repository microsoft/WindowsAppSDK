<#
.SYNOPSIS
    Generates docs/releases.json from the official Windows App SDK release lifecycle page on Microsoft Learn.

.PARAMETER SourceUrl
    URL of the Microsoft Learn release channels page containing the release-lifecycle table.

.PARAMETER OutputPath
    Destination path for the generated JSON file. Defaults to docs/releases.json.

.PARAMETER InputFile
    Optional local HTML file to parse instead of downloading SourceUrl.

.PARAMETER Check
    Validate that OutputPath is already up to date without modifying it. Exits non-zero if changes are needed.

.EXAMPLE
    .\tools\UpdateReleasesJson.ps1

.EXAMPLE
    .\tools\UpdateReleasesJson.ps1 -Check
#>

[CmdletBinding()]
Param(
    [string]$SourceUrl = 'https://learn.microsoft.com/en-us/windows/apps/windows-app-sdk/release-channels',
    [string]$OutputPath = (Join-Path $PSScriptRoot '..\docs\releases.json'),
    [string]$InputFile,
    [switch]$Check
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'

$canonicalSource = 'https://learn.microsoft.com/windows/apps/windows-app-sdk/release-channels#release-lifecycle'

function ConvertTo-PlainText {
    Param([string]$HtmlFragment)
    $noTags = [regex]::Replace($HtmlFragment, '<[^>]+>', '')
    $decoded = [System.Net.WebUtility]::HtmlDecode($noTags)
    return ([regex]::Replace($decoded, '\s+', ' ')).Trim()
}

function ConvertTo-IsoDate {
    Param(
        [string]$Value,
        [string]$FieldName,
        [string]$ReleaseVersion
    )
    try {
        $parsed = [datetime]::ParseExact($Value, 'MM/dd/yyyy', [System.Globalization.CultureInfo]::InvariantCulture)
        return $parsed.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
    }
    catch {
        throw "Failed to parse $FieldName ('$Value') for release '$ReleaseVersion' as MM/dd/yyyy."
    }
}

function Escape-JsonString {
    Param([string]$Value)
    return $Value.Replace('\', '\\').Replace('"', '\"')
}

if ($InputFile) {
    $html = Get-Content -Path $InputFile -Raw -Encoding UTF8
}
else {
    $response = Invoke-WebRequest -Uri $SourceUrl -UseBasicParsing
    $html = $response.Content
}

# Extract last-updated date from Learn page metadata when available.
$lastUpdated = $null
foreach ($metaName in @('updated_at', 'ms\.date')) {
    $metaMatch = [regex]::Match(
        $html,
        "<meta[^>]*name=""$metaName""[^>]*content=""([^""]+)""",
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )
    if ($metaMatch.Success) {
        $rawDate = $metaMatch.Groups[1].Value
        $parsedMeta = [datetimeoffset]::Parse($rawDate, [System.Globalization.CultureInfo]::InvariantCulture)
        $lastUpdated = $parsedMeta.UtcDateTime.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
        break
    }
}
if (-not $lastUpdated) {
    $lastUpdated = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
}

# Locate the release-lifecycle section and its first table.
$sectionMatch = [regex]::Match(
    $html,
    'id="release-lifecycle"[^>]*>.*?<table[^>]*>(.*?)</table>',
    [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Singleline
)
if (-not $sectionMatch.Success) {
    throw "Could not find the release-lifecycle table in the source page."
}
$tableHtml = $sectionMatch.Groups[1].Value

# Parse header columns so column reordering does not silently corrupt data.
$headerMatch = [regex]::Match(
    $tableHtml,
    '<thead[^>]*>.*?<tr[^>]*>(.*?)</tr>',
    [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Singleline
)
if (-not $headerMatch.Success) {
    throw "Could not find table headers in the release-lifecycle table."
}
$headerCells = [regex]::Matches(
    $headerMatch.Groups[1].Value,
    '<t[hd][^>]*>(.*?)</t[hd]>',
    [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Singleline
)
$columnIndex = @{}
for ($i = 0; $i -lt $headerCells.Count; $i++) {
    $headerName = (ConvertTo-PlainText $headerCells[$i].Groups[1].Value).ToLowerInvariant()
    $columnIndex[$headerName] = $i
}

$requiredColumns = @(
    'windows app sdk version',
    'original release date',
    'latest patch version',
    'patch release date',
    'end of servicing'
)
foreach ($col in $requiredColumns) {
    if (-not $columnIndex.ContainsKey($col)) {
        throw "Required column '$col' was not found in the release-lifecycle table."
    }
}

# Parse body rows.
$bodyMatch = [regex]::Match(
    $tableHtml,
    '<tbody[^>]*>(.*?)</tbody>',
    [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Singleline
)
if (-not $bodyMatch.Success) {
    throw "Could not find tbody in the release-lifecycle table."
}
$rowMatches = [regex]::Matches(
    $bodyMatch.Groups[1].Value,
    '<tr[^>]*>(.*?)</tr>',
    [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Singleline
)

$rawRows = @()
foreach ($rowMatch in $rowMatches) {
    $cellMatches = [regex]::Matches(
        $rowMatch.Groups[1].Value,
        '<td[^>]*>(.*?)</td>',
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Singleline
    )
    if ($cellMatches.Count -eq 0) {
        continue
    }

    $values = @()
    foreach ($cell in $cellMatches) {
        $values += ConvertTo-PlainText $cell.Groups[1].Value
    }

    $releaseVersion = $values[$columnIndex['windows app sdk version']]
    $releaseDate = ConvertTo-IsoDate $values[$columnIndex['original release date']] 'Original release date' $releaseVersion
    $latestPatchVersion = $values[$columnIndex['latest patch version']]
    $latestPatchDate = ConvertTo-IsoDate $values[$columnIndex['patch release date']] 'Patch release date' $releaseVersion
    $eolDate = ConvertTo-IsoDate $values[$columnIndex['end of servicing']] 'End of servicing' $releaseVersion

    $rawRows += [pscustomobject]@{
        ReleaseVersion          = $releaseVersion
        ReleaseDate             = $releaseDate
        LatestPatchVersion      = $latestPatchVersion
        LatestPatchReleaseDate  = $latestPatchDate
        EolDate                 = $eolDate
    }
}

if ($rawRows.Count -eq 0) {
    throw "No release rows were parsed from the release-lifecycle table."
}

# Count rows per major version to distinguish major-line entries (e.g. 2.0 -> 2.x)
# from per-minor entries (e.g. 1.8 -> 1.8.x, 1.0 -> 1.0.x).
$majorCounts = @{}
foreach ($row in $rawRows) {
    $parts = $row.ReleaseVersion -split '\.'
    if ($parts.Count -ge 1) {
        $major = $parts[0]
        if (-not $majorCounts.ContainsKey($major)) {
            $majorCounts[$major] = 0
        }
        $majorCounts[$major]++
    }
}

$entries = @()
foreach ($row in $rawRows) {
    $parts = $row.ReleaseVersion -split '\.'
    $versionRange = "$($row.ReleaseVersion).x"
    if ($parts.Count -eq 2 -and $parts[1] -eq '0') {
        $majorInt = 0
        if ([int]::TryParse($parts[0], [ref]$majorInt) -and $majorInt -ge 2 -and $majorCounts[$parts[0]] -eq 1) {
            $versionRange = "$($parts[0]).x"
        }
    }

    $entries += @(
        '    {',
        "      `"release-version`": `"$(Escape-JsonString $row.ReleaseVersion)`",",
        "      `"version-range`": `"$(Escape-JsonString $versionRange)`",",
        "      `"release-date`": `"$($row.ReleaseDate)`",",
        "      `"latest-patch-version`": `"$(Escape-JsonString $row.LatestPatchVersion)`",",
        "      `"latest-patch-release-date`": `"$($row.LatestPatchReleaseDate)`",",
        "      `"eol-date`": `"$($row.EolDate)`"",
        '    }'
    ) -join "`n"
}

$jsonLines = @(
    '{',
    '  "schema-version": 1,',
    "  `"last-updated`": `"$lastUpdated`",",
    "  `"source`": `"$canonicalSource`",",
    '  "releases": [',
    ($entries -join ",`n"),
    '  ]',
    '}'
)
$json = ($jsonLines -join "`n") + "`n"

$resolvedOutput = [System.IO.Path]::GetFullPath($OutputPath)
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

if ($Check) {
    if (-not (Test-Path -Path $resolvedOutput)) {
        Write-Error "Output file does not exist: $resolvedOutput"
        exit 1
    }
    $existing = [System.IO.File]::ReadAllText($resolvedOutput, $utf8NoBom)
    $normalizedExisting = $existing.Replace("`r`n", "`n")
    if ($normalizedExisting -ne $json) {
        Write-Error "docs/releases.json is out of date. Run .\tools\UpdateReleasesJson.ps1 to regenerate it."
        exit 1
    }
    Write-Host "docs/releases.json is up to date ($($rawRows.Count) releases, last-updated $lastUpdated)."
    exit 0
}

[System.IO.File]::WriteAllText($resolvedOutput, $json, $utf8NoBom)
Write-Host "Wrote $($rawRows.Count) releases to $resolvedOutput (last-updated $lastUpdated)."
