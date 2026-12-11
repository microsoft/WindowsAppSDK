# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.

<#
.SYNOPSIS
Validates the WinUI 3 dotnet new template pack end-to-end.

.DESCRIPTION
Builds (or consumes) the template NuGet package, reinstalls it locally, and
scaffolds every WinUI 3 project and item template. Apps with a Packaging option
are built in both modes without overriding the generated package settings.
Unit test templates build all runner/packaging combinations without overriding
their packaging.
Representative unpackaged XAML and Reactor apps are also published in Release;
their PRI and icon output is checked, followed by a startup smoke test unless
SkipAppLaunch is specified. Item templates are added to and built with both
packaged and unpackaged hosts. Legacy app builds still override WindowsPackageType=None.

.PARAMETER PackagePath
Path to an existing Microsoft.WindowsAppSDK.WinUI.CSharp.Templates .nupkg. When
omitted, the script runs dotnet pack to create a package under -PackOutputDirectory.

.PARAMETER Configuration
MSBuild configuration used for dotnet pack (default: Release).

.PARAMETER PackOutputDirectory
Directory (relative to the repo root or absolute) where dotnet pack should emit
the .nupkg (default: localpackages).

.PARAMETER Platforms
One or more MSBuild Platform values to validate for each template (default: x64).

.PARAMETER SkipAppLaunch
Skips published-app startup smoke tests and launching the generated WinUI apps
at the end of the run. Builds, publishes, and publish-output checks still occur.

.PARAMETER RunTimeoutSeconds
If greater than zero, any WinUI apps launched at the end of the run are
automatically closed after the specified number of seconds. A value of 0 keeps
them open until you close each window manually (default).

.PARAMETER DotnetSdkVersion
When specified, drops a global.json in the temporary working directory to pin
the .NET SDK version used for scaffolding and building. Accepts a full version
(e.g. 8.0.300) or a major.minor prefix with rollForward latestFeature
(e.g. 8.0). This closes the gap between CI (which installs a specific SDK) and
local dev boxes (which may have a newer SDK on the PATH).

.PARAMETER KeepWorkingDirectory
Preserves the temporary scaffolding directory instead of deleting it.

.EXAMPLE
PS> ./Test-DotnetNewTemplates.ps1

Builds the template pack, installs it, scaffolds every template, and runs app
templates for x64.

.EXAMPLE
PS> ./Test-DotnetNewTemplates.ps1 -PackagePath C:/tmp/Templates.nupkg -Platforms x64,arm64 -SkipAppLaunch

Installs the provided package and validates builds for both x64 and arm64
without launching the apps.

.EXAMPLE
PS> ./Test-DotnetNewTemplates.ps1 -DotnetSdkVersion 8.0

Pins the .NET 8.0.x SDK (latestFeature roll-forward) so builds match CI.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$PackagePath,

    [Parameter()]
    [string]$Configuration = 'Release',

    [Parameter()]
    [string]$PackOutputDirectory = 'localpackages',

    [Parameter()]
    [string[]]$Platforms = @('x64'),

    [Parameter()]
    [switch]$SkipAppLaunch,

    [Parameter()]
    [int]$RunTimeoutSeconds = 0,

    [Parameter()]
    [string]$DotnetSdkVersion,

    [Parameter()]
    [string]$WindowsAppSdkVersion = '1.8.260317003',

    [Parameter()]
    [switch]$KeepWorkingDirectory
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:exitCode = 0
# WindowsAppSDK NuGet version passed to `dotnet new --wasdk-version` when
# scaffolding. Defaults to a known-compatible floor for this test suite; callers
# can override it for explicit compatibility coverage.
$script:windowsAppSdkVersion = $WindowsAppSdkVersion
$results = New-Object System.Collections.Generic.List[object]
$appExecutables = New-Object System.Collections.Generic.List[object]
$dotnetPath = (Get-Command dotnet -ErrorAction Stop).Source
$workingRoot = $null
$originalNugetPackages = $env:NUGET_PACKAGES

function Write-Step {
    param([string]$Message)
    Write-Host "`n>> $Message" -ForegroundColor Cyan
}

function Add-Result {
    param(
        [string]$Template,
        [string]$Platform,
        [string]$Step,
        [string]$Status,
        [string]$Path
    )

    $results.Add([pscustomobject]@{
            Template = $Template
            Platform = $Platform
            Step     = $Step
            Status   = $Status
            Path     = $Path
        }) | Out-Null
}

function Invoke-DotnetCommand {
    param(
        [string[]]$Arguments,
        [string]$WorkingDirectory,
        [string]$Description,
        [switch]$CaptureOutput
    )

    $display = "dotnet {0}" -f ($Arguments -join ' ')
    Write-Step "$display ($Description)"

    Push-Location -Path $WorkingDirectory
    try {
        # Temporarily allow stderr from native commands to avoid treating
        # non-fatal messages (e.g. dotnet template update checks) as
        # terminating errors. Real failures are caught via $LASTEXITCODE.
        $savedEAP = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        if ($CaptureOutput.IsPresent) {
            $output = & $dotnetPath @Arguments 2>&1
        }
        else {
            & $dotnetPath @Arguments 2>&1 | ForEach-Object { Write-Host $_ }
        }
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $savedEAP
        Pop-Location
    }

    if ($exitCode -ne 0) {
        throw "dotnet $Description failed with exit code $exitCode"
    }

    if ($CaptureOutput.IsPresent) {
        return $output
    }
}

function Get-TemplatePackagePath {
    param(
        [string]$PackagePathOverride,
        [string]$ProjectPath,
        [string]$Configuration,
        [string]$PackOutputDirectory,
        [string]$RepoRoot
    )

    if ($PackagePathOverride) {
        if (-not (Test-Path -Path $PackagePathOverride -PathType Leaf)) {
            throw "PackagePath '$PackagePathOverride' does not exist."
        }
        return (Resolve-Path -Path $PackagePathOverride).Path
    }

    $packOutput = if ([System.IO.Path]::IsPathRooted($PackOutputDirectory)) {
        $PackOutputDirectory
    }
    else {
        Join-Path -Path $RepoRoot -ChildPath $PackOutputDirectory
    }

    if (-not (Test-Path -Path $packOutput)) {
        Write-Step "Creating pack output directory '$packOutput'"
        New-Item -ItemType Directory -Path $packOutput -Force | Out-Null
    }

    Invoke-DotnetCommand -Arguments @('pack', $ProjectPath, '-c', $Configuration, '-o', $packOutput) -WorkingDirectory $RepoRoot -Description "pack template project"

    $package = Get-ChildItem -Path $packOutput -Filter 'Microsoft.WindowsAppSDK*.nupkg' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $package) {
        throw "No template package was produced in '$packOutput'."
    }
    return $package.FullName
}

function Remove-TemplatePackIfPresent {
    param([string]$RepoRoot)

    try {
        Invoke-DotnetCommand -Arguments @('new', 'uninstall', 'Microsoft.WindowsAppSDK.WinUI.CSharp.Templates') -WorkingDirectory $RepoRoot -Description 'uninstall existing template pack'
    }
    catch {
        Write-Step 'Template pack uninstall reported no installed instances; continuing.'
    }
}

function Install-TemplatePack {
    param(
        [string]$RepoRoot,
        [string]$PackageToInstall
    )

    Remove-StaleTemplateEnginePackage -PackagePath $PackageToInstall
    Invoke-DotnetCommand -Arguments @('new', 'install', $PackageToInstall) -WorkingDirectory $RepoRoot -Description 'install template pack'
}

function Remove-StaleTemplateEnginePackage {
    param([string]$PackagePath)

    $packageFileName = [System.IO.Path]::GetFileName($PackagePath)
    $templateEngineDir = Join-Path -Path $env:USERPROFILE -ChildPath '.templateengine\packages'
    if (-not (Test-Path -Path $templateEngineDir -PathType Container)) {
        return
    }

    $cachedPackage = Join-Path -Path $templateEngineDir -ChildPath $packageFileName
    if (Test-Path -Path $cachedPackage -PathType Leaf) {
        Write-Step "Removing cached template package '$cachedPackage'"
        Remove-Item -Path $cachedPackage -Force
    }
}

function Get-AppExecutablePath {
    param(
        [string]$ProjectPath,
        [string]$ProjectName,
        [string]$Platform
    )

    $binFolder = Join-Path -Path $ProjectPath -ChildPath 'bin'
    if ($Platform) {
        $binFolder = Join-Path -Path $binFolder -ChildPath "$Platform\Debug"
    }
    if (-not (Test-Path -Path $binFolder -PathType Container)) {
        return $null
    }

    $exe = Get-ChildItem -Path $binFolder -Filter "$ProjectName.exe" -Recurse -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($exe) {
        return $exe.FullName
    }
    return $null
}

function Launch-AppExecutables {
    param([int]$TimeoutSeconds)

    if ($appExecutables.Count -eq 0) {
        Write-Step 'No WinUI executables were recorded for launch.'
        return
    }

    Write-Step 'Launching WinUI apps for manual validation...'
    foreach ($entry in $appExecutables) {
        Write-Host "Launching $($entry.Template) ($($entry.Platform)) -> $($entry.Path)" -ForegroundColor Yellow
        try {
            $process = Start-Process -FilePath $entry.Path -PassThru -WindowStyle Normal
            if ($TimeoutSeconds -gt 0) {
                $exited = $process.WaitForExit($TimeoutSeconds * 1000)
                if (-not $exited) {
                    Write-Warning "App '$($entry.Path)' is still running after $TimeoutSeconds seconds; terminating process."
                    $process.Kill()
                }
                elseif ($process.ExitCode -ne 0) {
                    Write-Warning "App '$($entry.Path)' exited with code $($process.ExitCode)."
                }
            }
        }
        catch {
            Write-Warning "Failed to start '$($entry.Path)': $_"
        }
    }

    if ($TimeoutSeconds -le 0) {
        Write-Host "`nAll WinUI apps are running. Manually validate them and close each window when finished." -ForegroundColor Cyan
    }
}

function New-ProjectFromTemplate {
    param(
        [string]$TemplateShortName,
        [string]$ProjectName,
        [string]$OutputPath,
        [string]$WorkingDirectory,
        [string]$WindowsAppSdkVersion,
        [string[]]$AdditionalArguments = @()
    )

    if (-not (Test-Path -Path $OutputPath)) {
        New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
    }

    $createArgs = @('new', $TemplateShortName, '-n', $ProjectName, '-o', $OutputPath, '--force', '--no-update-check')
    if (-not [string]::IsNullOrWhiteSpace($WindowsAppSdkVersion)) {
        $createArgs += @('--wasdk-version', $WindowsAppSdkVersion)
    }
    $createArgs += $AdditionalArguments
    Invoke-DotnetCommand -Arguments $createArgs -WorkingDirectory $WorkingDirectory -Description "create $TemplateShortName template"
}

function Write-ResolvedPackageVersions {
    param(
        [string]$ProjectFile,
        [string]$ProjectPath
    )

    # Templates pin WindowsAppSDK and the SDK build tools to whatever the feed
    # serves as latest when scaffolded. Log the resolved
    # versions before building, so a failed build shows which ones it used.
    # Logging must never fail the run, hence Continue + try/finally.
    Write-Step "Resolving package versions for $(Split-Path -Path $ProjectFile -Leaf)"
    $savedEAP = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        Push-Location -Path $ProjectPath
        & $dotnetPath restore $ProjectFile 2>&1 | ForEach-Object { Write-Host $_ }
        $packages = & $dotnetPath list $ProjectFile package --include-transitive 2>&1
        $packages | ForEach-Object { Write-Host $_ }
        $key = $packages | Select-String -Pattern 'Microsoft\.WindowsAppSDK|Microsoft\.Windows\.SDK\.BuildTools'
        if ($key) {
            Write-Host '>> Resolved key package versions:'
            $key | ForEach-Object { Write-Host "     $($_.Line.Trim())" }
        }
    }
    catch {
        Write-Warning "Could not list resolved package versions: $_"
    }
    finally {
        Pop-Location
        $ErrorActionPreference = $savedEAP
    }
}

function Test-WinUiProjectTemplate {
    param(
        [string]$TemplateShortName,
        [ValidateSet('App', 'FileBasedApp', 'Library', 'Test')]
        [string]$Kind,
        [string]$Platform,
        [string]$WorkingRoot,
        [ValidateSet('VSTest', 'Microsoft.Testing.Platform')]
        [string]$TestRunner = 'VSTest',
        [ValidateSet('Packaged', 'Unpackaged')]
        [string]$Packaging = 'Packaged'
    )

    $projectName = '{0}_{1}_{2}' -f $TemplateShortName, $Platform, ([Guid]::NewGuid().ToString('N').Substring(0, 8))
    $projectPath = Join-Path -Path $WorkingRoot -ChildPath $projectName
    $createArguments = @()
    $resultTemplate = $TemplateShortName
    if ($Kind -eq 'Test') {
        $createArguments = @('--test-runner', $TestRunner, '--packaging', $Packaging)
        $resultTemplate = "$TemplateShortName ($TestRunner, $Packaging)"
    }
    # Reactor templates have no --wasdk-version option: Windows App SDK comes
    # transitively from Microsoft.UI.Reactor (WinUI + Runtime), not the metapackage.
    $wasdkVersion = if ($TemplateShortName -like 'reactor*') { $null } else { $script:windowsAppSdkVersion }
    New-ProjectFromTemplate -TemplateShortName $TemplateShortName -ProjectName $projectName -OutputPath $projectPath -WorkingDirectory $WorkingRoot -WindowsAppSdkVersion $wasdkVersion -AdditionalArguments $createArguments
    Add-Result -Template $resultTemplate -Platform $Platform -Step 'create' -Status 'Succeeded' -Path $projectPath

    # A file-based app template scaffolds a single <name>.cs whose #: directives replace the .csproj.
    $projectFileExtension = if ($Kind -eq 'FileBasedApp') { '.cs' } else { '.csproj' }
    $projectFile = Join-Path -Path $projectPath -ChildPath "$projectName$projectFileExtension"

    Write-ResolvedPackageVersions -ProjectFile $projectFile -ProjectPath $projectPath

    switch ($Kind) {
        'App' {
            Invoke-DotnetCommand -Arguments @('build', $projectFile, '-p:Configuration=Debug', "-p:Platform=$Platform", '-p:WindowsPackageType=None') -WorkingDirectory $projectPath -Description 'build app template'
            Add-Result -Template $TemplateShortName -Platform $Platform -Step 'build' -Status 'Succeeded' -Path $projectFile

            $exePath = Get-AppExecutablePath -ProjectPath $projectPath -ProjectName $projectName
            if ($exePath) {
                $appExecutables.Add([pscustomobject]@{
                        Template = $TemplateShortName
                        Platform = $Platform
                        Path     = $exePath
                    }) | Out-Null
            }
            else {
                Write-Warning "Unable to locate executable for template '$TemplateShortName' at '$projectPath'."
            }
        }
        'FileBasedApp' {
            # The scaffold must stay a single file: no .csproj, .gitignore, or assets.
            $scaffolded = @(Get-ChildItem -Path $projectPath -Recurse -Force -File)
            if ($scaffolded.Count -ne 1 -or $scaffolded[0].Name -ne "$projectName.cs") {
                $scaffoldedNames = ($scaffolded | ForEach-Object { $_.Name }) -join ', '
                throw "Template '$TemplateShortName' should scaffold only '$projectName.cs', but produced: $scaffoldedNames"
            }

            # Builds the default (packaged) configuration. The output goes to the SDK's
            # file-based app cache (%TEMP%\dotnet\runfile), not $projectPath, so there is
            # no executable to record for launching.
            Invoke-DotnetCommand -Arguments @('build', $projectFile, '-p:Configuration=Debug', "-p:Platform=$Platform") -WorkingDirectory $projectPath -Description 'build file-based app template'
            Add-Result -Template $TemplateShortName -Platform $Platform -Step 'build' -Status 'Succeeded' -Path $projectFile
        }
        'Library' {
            Invoke-DotnetCommand -Arguments @('build', $projectFile, '-c', 'Debug') -WorkingDirectory $projectPath -Description 'build library template'
            Add-Result -Template $TemplateShortName -Platform 'AnyCPU' -Step 'build' -Status 'Succeeded' -Path $projectFile
        }
        'Test' {
            # MTP and unpackaged VSTest support dotnet test; packaged VSTest needs
            # vstest.console.exe or Test Explorer. This matrix checks builds only.
            Invoke-DotnetCommand -Arguments @('build', $projectFile, '-p:Configuration=Debug', "-p:Platform=$Platform", '-p:WarningsAsErrors=MSTEST0032') -WorkingDirectory $projectPath -Description "build $resultTemplate"
            Add-Result -Template $resultTemplate -Platform $Platform -Step 'build' -Status 'Succeeded' -Path $projectFile
        }
    }
}

function Test-PackagingParameters {
    param([string]$TemplatesRoot)

    foreach ($config in Get-ChildItem -LiteralPath $TemplatesRoot -Recurse -Force -Filter template.json) {
        $template = Get-Content -LiteralPath $config.FullName -Raw | ConvertFrom-Json
        if ($template.symbols.PSObject.Properties.Name -notcontains 'Packaging' -or
            @($template.shortName) -contains 'winui-unittest') {
            continue
        }
        if ($template.symbols.Packaging.defaultValue -ne 'Packaged') {
            throw "Packaging must default to Packaged in '$($config.FullName)'."
        }
        if ($template.symbols.PSObject.Properties.Name -notcontains 'publisherDn') {
            continue
        }
        $parameters = @($template.symbols.PSObject.Properties |
            Where-Object { $_.Value.type -eq 'parameter' } |
            ForEach-Object { $_.Name })
        if (($parameters[-3..-1] -join ',') -ne 'Packaging,publisherDn,publisherDisplay') {
            throw "Packaging and publisher parameters must be last in '$($config.FullName)'."
        }
        foreach ($publisher in @('publisherDn', 'publisherDisplay')) {
            if ($template.symbols.$publisher.isEnabled -ne '(Packaging == "Packaged")') {
                throw "Publisher fields must be disabled when unpackaged in '$($config.FullName)'."
            }
        }
        $idePath = Join-Path -Path $config.DirectoryName -ChildPath 'ide.host.json'
        $ide = Get-Content -LiteralPath $idePath -Raw | ConvertFrom-Json
        if (($ide.symbolInfo[-3..-1].id -join ',') -ne 'Packaging,publisherDn,publisherDisplay') {
            throw "Packaging and publisher fields must be last in '$idePath'."
        }
    }
}

function Test-UnpackagedPublish {
    param(
        [string]$TemplateShortName,
        [string]$ProjectName,
        [string]$ProjectPath,
        [string]$Platform
    )

    $projectFile = Join-Path -Path $ProjectPath -ChildPath "$ProjectName.csproj"
    $publishPath = Join-Path -Path $ProjectPath -ChildPath "publish\$Platform"
    Invoke-DotnetCommand -Arguments @('publish', $projectFile, '-c', 'Release', "-p:Platform=$Platform", "-r", "win-$($Platform.ToLowerInvariant())", '-o', $publishPath) -WorkingDirectory $ProjectPath -Description "publish $TemplateShortName (Unpackaged)"
    foreach ($relativePath in @("$ProjectName.exe", "$ProjectName.pri", 'Assets\AppIcon.ico')) {
        if (-not (Test-Path -LiteralPath (Join-Path -Path $publishPath -ChildPath $relativePath) -PathType Leaf)) {
            throw "Published '$TemplateShortName' (Unpackaged, $Platform) is missing '$relativePath'."
        }
    }
    Add-Result -Template $TemplateShortName -Platform $Platform -Step 'unpackaged publish output' -Status 'Succeeded' -Path $publishPath

    $hostArchitecture = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    if ($SkipAppLaunch.IsPresent -or ($Platform -ieq 'ARM64' -and $hostArchitecture -ine 'ARM64')) {
        Add-Result -Template $TemplateShortName -Platform $Platform -Step 'published startup' -Status 'Skipped' -Path $publishPath
        return
    }

    $executable = Join-Path -Path $publishPath -ChildPath "$ProjectName.exe"
    $process = Start-Process -FilePath $executable -WorkingDirectory $publishPath -PassThru
    try {
        $deadline = [DateTime]::UtcNow.AddSeconds(15)
        do {
            Start-Sleep -Milliseconds 250
            $process.Refresh()
            if ($process.HasExited) {
                throw "Published '$TemplateShortName' exited during startup with code $($process.ExitCode)."
            }
        } while ($process.MainWindowHandle -eq [IntPtr]::Zero -and [DateTime]::UtcNow -lt $deadline)

        if ($process.MainWindowHandle -eq [IntPtr]::Zero) {
            throw "Published '$TemplateShortName' did not create a window within 15 seconds."
        }
        if ($process.WaitForExit(5000)) {
            throw "Published '$TemplateShortName' exited after creating its window with code $($process.ExitCode)."
        }
        Add-Result -Template $TemplateShortName -Platform $Platform -Step 'published startup' -Status 'Succeeded' -Path $executable
    }
    finally {
        if (-not $process.HasExited) {
            Stop-Process -Id $process.Id -Force
            $process.WaitForExit()
        }
        $process.Dispose()
    }
}

function Test-PackagingOptions {
    param(
        [string]$TemplateShortName,
        [string]$Kind,
        [string]$WorkingRoot,
        [string[]]$Platforms
    )

    foreach ($packaging in @('Default', 'Packaged', 'Unpackaged')) {
        $projectName = 'Packaging_{0}_{1}' -f $TemplateShortName.Replace('-', '_'), $packaging
        $projectPath = Join-Path -Path $WorkingRoot -ChildPath $projectName
        $createArgs = @('new', $TemplateShortName, '-n', $projectName, '-o', $projectPath, '--no-update-check')
        if ($packaging -ne 'Default') {
            $createArgs += @('--packaging', $packaging)
        }
        # Reactor templates have no --wasdk-version option (Windows App SDK comes from Microsoft.UI.Reactor).
        if ($TemplateShortName -notlike 'reactor*') {
            $createArgs += @('--wasdk-version', $script:windowsAppSdkVersion)
        }
        Invoke-DotnetCommand -Arguments $createArgs -WorkingDirectory $WorkingRoot -Description "create $TemplateShortName ($packaging)"
        $unpackaged = $packaging -eq 'Unpackaged'

        if ($Kind -eq 'FileBasedApp') {
            $files = @(Get-ChildItem -LiteralPath $projectPath -Recurse -Force -File)
            if ($files.Count -ne 1 -or $files[0].Name -ne "$projectName.cs") {
                throw "Template '$TemplateShortName' must remain a single-file app ($packaging)."
            }
            $source = Get-Content -LiteralPath $files[0].FullName -Raw
            if (($source -match '(?m)^#:property WindowsPackageType=None\s*$') -ne $unpackaged) {
                throw "Incorrect WindowsPackageType for '$TemplateShortName' ($packaging)."
            }
        }
        else {
            $projectFile = Join-Path -Path $projectPath -ChildPath "$projectName.csproj"
            [xml]$project = Get-Content -LiteralPath $projectFile -Raw
            $packageType = $project.SelectSingleNode('/Project/PropertyGroup/WindowsPackageType')
            $msixTooling = $project.SelectSingleNode('/Project/PropertyGroup/EnableMsixTooling')
            $msixReference = $project.SelectSingleNode('//PackageReference[@Include="Microsoft.Windows.SDK.BuildTools.MSIX"]')
            $winappReference = $project.SelectSingleNode('//PackageReference[@Include="Microsoft.Windows.SDK.BuildTools.WinApp"]')
            $msixCapability = $project.SelectSingleNode('//ProjectCapability[@Include="Msix"]')
            $packageMenu = $project.SelectSingleNode('//HasPackageAndPublishMenu')
            $manifestPath = Join-Path -Path $projectPath -ChildPath 'Package.appxmanifest'
            $assetsPath = Join-Path -Path $projectPath -ChildPath 'Assets'
            $iconPath = Join-Path -Path $assetsPath -ChildPath 'AppIcon.ico'
            $applicationIcon = $project.SelectSingleNode('/Project/PropertyGroup/ApplicationIcon')
            $iconContent = $project.SelectSingleNode('//Content[@Include="Assets\AppIcon.ico"]')
            if (-not (Test-Path -LiteralPath $iconPath) -or -not $applicationIcon -or
                $applicationIcon.InnerText -ne 'Assets\AppIcon.ico' -or -not $iconContent) {
                throw "Application icon missing in '$TemplateShortName' ($packaging)."
            }
            $launchSettings = Get-Content -LiteralPath (Join-Path -Path $projectPath -ChildPath 'Properties\launchSettings.json') -Raw | ConvertFrom-Json
            $commands = @($launchSettings.profiles.PSObject.Properties | ForEach-Object { $_.Value.commandName })
            $profileArgs = @($launchSettings.profiles.PSObject.Properties |
                ForEach-Object { $_.Value.PSObject.Properties['commandLineArgs'] } | Where-Object { $_ } | ForEach-Object { $_.Value })

            # A bare '--devtools' starts Reactor's MCP-server session; the dev menu needs '--devtools app'.
            if ($profileArgs -contains '--devtools' -or
                ($unpackaged -and $TemplateShortName -like 'reactor*' -and $profileArgs -notcontains '--devtools app')) {
                throw "Reactor devtools launch profile must pass '--devtools app' in '$TemplateShortName' ($packaging)."
            }

            # Packaged projects list the MsixPackage profile first, as the Visual Studio F5 default, and keep a
            # Project profile because 'dotnet run' can only apply Project or Executable profiles.
            if ($unpackaged) {
                if (-not $packageType -or $packageType.InnerText -ne 'None' -or
                    -not $msixTooling -or $msixTooling.InnerText -ne 'false' -or
                    -not $msixReference -or
                    $winappReference -or $msixCapability -or $packageMenu -or
                    (Test-Path -LiteralPath $manifestPath) -or
                    $commands -contains 'MsixPackage' -or $commands -notcontains 'Project') {
                    throw "Packaged content or settings remain in '$TemplateShortName' (Unpackaged)."
                }
                Assert-CsprojPackageVersionPinned -CsprojPath $projectFile -PackageName 'Microsoft.Windows.SDK.BuildTools.MSIX'
                $assets = @(Get-ChildItem -LiteralPath $assetsPath -Recurse -File)
                if ($assets.Count -ne 1 -or $assets[0].Name -ne 'AppIcon.ico') {
                    throw "MSIX-only assets remain in '$TemplateShortName' (Unpackaged)."
                }
                $sources = Get-ChildItem -LiteralPath $projectPath -Recurse -File |
                    Where-Object { $_.Extension -in @('.cs', '.xaml', '.csproj') }
                foreach ($sourceFile in $sources) {
                    if ((Get-Content -LiteralPath $sourceFile.FullName -Raw) -match 'Assets[\\/](?!AppIcon\.ico)') {
                        throw "Reference to excluded assets in '$($sourceFile.FullName)'."
                    }
                }
            }
            elseif ($packageType -or -not $msixTooling -or $msixTooling.InnerText -ne 'true' -or
                $msixReference -or
                -not $winappReference -or -not $msixCapability -or -not $packageMenu -or
                -not (Test-Path -LiteralPath $manifestPath) -or -not (Test-Path -LiteralPath $assetsPath) -or
                $commands[0] -ne 'MsixPackage' -or $commands -notcontains 'Project') {
                throw "Packaged content or settings missing in '$TemplateShortName' ($packaging)."
            }
        }
        Add-Result -Template $TemplateShortName -Platform 'N/A' -Step "packaging: $packaging" -Status 'Succeeded' -Path $projectPath
        if ($packaging -ne 'Default') {
            foreach ($platform in $Platforms) {
                Invoke-DotnetCommand -Arguments @('build', $projectFile, '-c', 'Debug', "-p:Platform=$platform", '-r', "win-$($platform.ToLowerInvariant())") -WorkingDirectory $projectPath -Description "build $TemplateShortName ($packaging)"
                Add-Result -Template $TemplateShortName -Platform $platform -Step "build: $packaging" -Status 'Succeeded' -Path $projectFile
                if ($unpackaged) {
                    $exePath = Get-AppExecutablePath -ProjectPath $projectPath -ProjectName $projectName -Platform $platform
                    if ($exePath) {
                        $appExecutables.Add([pscustomobject]@{
                                Template = $TemplateShortName
                                Platform = $platform
                                Path     = $exePath
                            }) | Out-Null
                    }
                    else {
                        Write-Warning "Unable to locate executable for template '$TemplateShortName' at '$projectPath'."
                    }
                }
                if ($unpackaged -and $TemplateShortName -in @('winui', 'reactor')) {
                    Test-UnpackagedPublish -TemplateShortName $TemplateShortName -ProjectName $projectName -ProjectPath $projectPath -Platform $platform
                }
            }
        }
    }
}

function Test-ItemTemplates {
    param(
        [string]$WorkingRoot,
        [string]$Platform
    )

    $itemTemplates = @(
        @{ ShortName = 'winui-page'; Name = 'SettingsPage' },
        @{ ShortName = 'winui-window'; Name = 'SecondaryWindow' },
        @{ ShortName = 'winui-usercontrol'; Name = 'ProfileCard' },
        @{ ShortName = 'winui-templatedcontrol'; Name = 'DashboardControl' },
        @{ ShortName = 'winui-resourcedictionary'; Name = 'Colors' },
        @{ ShortName = 'winui-resw'; Name = 'Strings' },
        @{ ShortName = 'winui-dialog'; Name = 'ConfirmationDialog' }
    )

    foreach ($packaging in @('Packaged', 'Unpackaged')) {
        $hostName = 'ItemHost_{0}_{1}' -f $packaging, ([Guid]::NewGuid().ToString('N').Substring(0, 8))
        $hostPath = Join-Path -Path $WorkingRoot -ChildPath $hostName
        $hostTemplate = "winui (item host, $packaging)"
        New-ProjectFromTemplate -TemplateShortName 'winui' -ProjectName $hostName -OutputPath $hostPath -WorkingDirectory $WorkingRoot -WindowsAppSdkVersion $script:windowsAppSdkVersion -AdditionalArguments @('--packaging', $packaging)
        Add-Result -Template $hostTemplate -Platform $Platform -Step 'create' -Status 'Succeeded' -Path $hostPath

        $projectFile = Join-Path -Path $hostPath -ChildPath "$hostName.csproj"
        foreach ($item in $itemTemplates) {
            $args = @('new', $item.ShortName, '-n', $item.Name, '--project', $projectFile, '--force', '--no-update-check')
            Invoke-DotnetCommand -Arguments $args -WorkingDirectory $hostPath -Description "create item template $($item.ShortName) ($packaging)"
            Add-Result -Template $item.ShortName -Platform $Platform -Step "add item: $packaging" -Status 'Succeeded' -Path $projectFile
        }

        Invoke-DotnetCommand -Arguments @('build', $projectFile, '-p:Configuration=Debug', "-p:Platform=$Platform", '-r', "win-$($Platform.ToLowerInvariant())") -WorkingDirectory $hostPath -Description "build item host ($packaging)"
        Add-Result -Template $hostTemplate -Platform $Platform -Step 'build' -Status 'Succeeded' -Path $projectFile
    }
}

function Assert-CsprojPackageVersion {
    param(
        [string]$CsprojPath,
        [string]$PackageName,
        [string]$ExpectedVersion
    )

    [xml]$csproj = Get-Content -Path $CsprojPath
    $ref = $csproj.SelectNodes('//PackageReference') |
        Where-Object { $_.Include -eq $PackageName }
    if (-not $ref) {
        throw "PackageReference '$PackageName' not found in '$CsprojPath'"
    }
    if ($ref.Version -ne $ExpectedVersion) {
        throw "PackageReference '$PackageName' has Version='$($ref.Version)' but expected '$ExpectedVersion' in '$CsprojPath'"
    }
}

function Assert-CsprojPackageVersionPinned {
    # Asserts the template's add-package post action replaced the '*' placeholder
    # with a concrete version.
    param(
        [string]$CsprojPath,
        [string]$PackageName
    )

    [xml]$csproj = Get-Content -Path $CsprojPath
    $ref = $csproj.SelectNodes('//PackageReference') |
        Where-Object { $_.Include -eq $PackageName }
    if (-not $ref) {
        throw "PackageReference '$PackageName' not found in '$CsprojPath'"
    }
    if ($ref.Version -notmatch '^\d+(\.\d+){1,3}(-[0-9A-Za-z.-]+)?$') {
        throw "PackageReference '$PackageName' has Version='$($ref.Version)' but expected a concrete pinned version in '$CsprojPath'"
    }
    Write-Step "$PackageName pinned to $($ref.Version)"
}

function Get-LatestOfficialWasdkVersion {
    # Returns the latest official Microsoft.WindowsAppSDK version number from the
    # package source. NuGet only distinguishes stable vs prerelease, but some
    # stable-tagged builds (2.63.x) aren't shipping releases, so we skip those and
    # take the highest remaining. Reads the version list only (auth via the build
    # token); packages are still restored normally. Returns $null on failure.
    # If those excluded builds ever move off 2.63.x, update $excludedVersionPrefixes.
    $sourceFeed = 'https://microsoft.pkgs.visualstudio.com/ProjectReunion/_packaging/Project.Reunion.nuget.internal/nuget/v3/flat2/microsoft.windowsappsdk/index.json'
    $excludedVersionPrefixes = @('2.63.')
    $token = $env:SYSTEM_ACCESSTOKEN
    try {
        # SYSTEM_ACCESSTOKEN is a pipeline variable. Use nuget CLI when running outside of pipeline runs
        if ([string]::IsNullOrWhiteSpace($token)) {
            Write-Warning "SYSTEM_ACCESSTOKEN is not set; cannot query package source for latest official Microsoft.WindowsAppSDK version. Using NuGet CLI instead"
            $packageId = 'Microsoft.WindowsAppSDK'
            $sourceFeed = 'https://microsoft.pkgs.visualstudio.com/ProjectReunion/_packaging/Project.Reunion.nuget.internal/nuget/v3/index.json'
            $json = & dotnet package search $packageId `
                --source $sourceFeed `
                --exact-match `
                --format json `
                --verbosity quiet

            if ($LASTEXITCODE -ne 0) {
                throw "dotnet package search failed with exit code $LASTEXITCODE."
            }

            $response = $json | ConvertFrom-Json

            $problems = @()

            if ($response.PSObject.Properties['problems']) {
                $problems += @($response.problems)
            }

            foreach ($result in @($response.searchResult)) {
                if ($result.PSObject.Properties['problems']) {
                    $problems += @($result.problems)
                }
            }

            if ($problems.Count -gt 0) {
                throw ($problems | ForEach-Object { $_.text } | Join-String -Separator "`n")
            }

            $versions = foreach ($result in @($response.searchResult)) {
                foreach ($package in @($result.packages)) {
                    if ($package.id -ine $packageId) {
                        continue
                    }

                    if ($package.PSObject.Properties['version']) {
                        $package.version
                    }
                    elseif ($package.PSObject.Properties['latestVersion']) {
                        $package.latestVersion
                    }
                }
            }
            $latest = $versions |
                Where-Object {
                    $version = $_
                    -not ($excludedVersionPrefixes | Where-Object {
                        $version.StartsWith($_)
                    })
                } |
                ForEach-Object {
                    [pscustomobject]@{
                        Raw = $_
                        Ver = [version]$_
                    }
                } |
                Sort-Object Ver -Descending |
                Select-Object -First 1

            return $latest.Raw
        }
        else
        {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            $response = Invoke-RestMethod -Uri $sourceFeed -Headers @{ Authorization = "Bearer $token" } -TimeoutSec 30 -ErrorAction Stop
            $latest = $null
            foreach ($v in $response.versions) {
                if ($v -match '-') { continue }   # skip prerelease
                $excluded = $false
                foreach ($p in $excludedVersionPrefixes) { if ($v.StartsWith($p)) { $excluded = $true; break } }
                if ($excluded) { continue }
                $parsed = $null
                if (-not [version]::TryParse($v, [ref]$parsed)) { continue }
                if (($null -eq $latest) -or ($parsed -gt $latest.Ver)) {
                    $latest = [pscustomobject]@{ Raw = $v; Ver = $parsed }
                }
            }
            if ($latest) {
                Write-Host "Latest official Microsoft.WindowsAppSDK = $($latest.Raw) (excluded prerelease and $($excludedVersionPrefixes -join ', ')*)"
                return $latest.Raw
            }
            Write-Warning "No official Microsoft.WindowsAppSDK version found on the package source."
            return $null
        }
    }
    catch {
        Write-Warning "Failed to query the package source for versions: $($_.Exception.Message)"
        return $null
    }
}

try {
    $repoRoot = (Resolve-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath '..\..\..')).Path
    $templateProject = Join-Path -Path $repoRoot -ChildPath 'dev\Templates\Dotnet\WinAppSdk.CSharp.DotnetNewTemplates.csproj'
    # MakePRI cannot resolve long package paths containing parent-directory segments.
    $tempBase = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath 'WASDK'
    $workingRoot = Join-Path -Path $tempBase -ChildPath ([Guid]::NewGuid().ToString('N'))

    if (Test-Path -Path $workingRoot) {
        Remove-Item -Path $workingRoot -Recurse -Force
    }
    New-Item -ItemType Directory -Path $workingRoot -Force | Out-Null

    $nugetFallback = Join-Path -Path $workingRoot -ChildPath '.nuget'
    New-Item -ItemType Directory -Path $nugetFallback -Force | Out-Null
    $env:NUGET_PACKAGES = $nugetFallback

    # Disable the MSBuild server to avoid lingering processes on CI agents.
    $env:DOTNET_CLI_DO_NOT_USE_MSBUILD_SERVER = 'true'

    # Pin the .NET SDK version when requested so the temp directory (which is
    # outside the repo tree and has no global.json) uses the same SDK that CI
    # installs instead of the highest version on the local machine.
    if ($DotnetSdkVersion) {
        $globalJsonPath = Join-Path -Path $workingRoot -ChildPath 'global.json'
        # A major.minor prefix (e.g. "8.0") uses latestFeature roll-forward so
        # any installed 8.0.xxx patch works. A full version pins exactly.
        $parts = $DotnetSdkVersion.Split('.')
        if ($parts.Count -le 2) {
            $sdkVersion = "$DotnetSdkVersion.100"
            $rollForward = 'latestFeature'
        }
        else {
            $sdkVersion = $DotnetSdkVersion
            $rollForward = 'latestPatch'
        }
        $globalJson = @{
            sdk = [ordered]@{
                version     = $sdkVersion
                rollForward = $rollForward
            }
        } | ConvertTo-Json -Depth 3
        Set-Content -Path $globalJsonPath -Value $globalJson -Encoding UTF8
        Write-Step "Dropped global.json pinning SDK to $sdkVersion (rollForward: $rollForward)"
    }

    # Generate a NuGet.config so scaffolded projects resolve packages from
    # internal feeds only. The repo's NuGet.config has relative local-source
    # paths (tools/nuget, localpackages) that don't exist under the temp
    # directory, and nuget.org may be blocked by CI network isolation.
    # We extract only the remote (https) feeds from the repo config.
    $repoNugetConfig = Join-Path -Path $repoRoot -ChildPath 'NuGet.config'
    $workNugetConfig = Join-Path -Path $workingRoot -ChildPath 'NuGet.config'
    if (Test-Path -Path $repoNugetConfig -PathType Leaf) {
        [xml]$srcConfig = Get-Content -Path $repoNugetConfig
        $remoteSources = $srcConfig.configuration.packageSources.add |
            Where-Object { $_.value -match '^https?://' }

        if (-not $remoteSources) {
            throw "No remote (https) NuGet sources found in $repoNugetConfig."
        }

        $configLines = @(
            '<?xml version="1.0" encoding="utf-8"?>'
            '<configuration>'
            '  <packageSources>'
            '    <clear />'
        )
        foreach ($src in $remoteSources) {
            $configLines += '    <add key="{0}" value="{1}" />' -f $src.key, $src.value
        }
        $configLines += @(
            '  </packageSources>'
            '  <disabledPackageSources>'
            '    <clear />'
            '  </disabledPackageSources>'
            '  <fallbackPackageFolders>'
            '    <clear />'
            '  </fallbackPackageFolders>'
            '</configuration>'
        )
        $configLines | Set-Content -Path $workNugetConfig -Encoding UTF8
        Write-Step "Generated NuGet.config with remote feeds in working directory"
    }

    $packageToInstall = Get-TemplatePackagePath -PackagePathOverride $PackagePath -ProjectPath $templateProject -Configuration $Configuration -PackOutputDirectory $PackOutputDirectory -RepoRoot $repoRoot
    Write-Step "Using template package '$packageToInstall'"
    Write-Step "Active .NET SDK: $(& $dotnetPath --version)"

    # '*' means "latest official": resolve the number from the package source, then
    # scaffold with that exact version. Fail fast if we can't get it.
    if ($script:windowsAppSdkVersion -eq '*') {
        $latestOfficial = Get-LatestOfficialWasdkVersion
        if (-not $latestOfficial) {
            throw "Could not determine the latest official Microsoft.WindowsAppSDK version from the package source; cannot resolve '*'. See the warning above."
        }
        $script:windowsAppSdkVersion = $latestOfficial
        Write-Step "Using latest official WindowsAppSDK $latestOfficial."
    }

    Write-Step "WindowsAppSDK version for scaffolding: $script:windowsAppSdkVersion"

    Remove-TemplatePackIfPresent -RepoRoot $repoRoot
    Install-TemplatePack -RepoRoot $repoRoot -PackageToInstall $packageToInstall

    Test-PackagingParameters -TemplatesRoot (Join-Path -Path $PSScriptRoot -ChildPath 'templates')

    $projectTemplates = @(
        @{ ShortName = 'winui'; Kind = 'App' },
        @{ ShortName = 'winui-navview'; Kind = 'App' },
        @{ ShortName = 'winui-mvvm'; Kind = 'App' },
        @{ ShortName = 'winui-tabview'; Kind = 'App' },
        @{ ShortName = 'winui-lib'; Kind = 'Library' },
        # Reactor (Microsoft.UI.Reactor) app templates: pure C#, dotnet-new-only.
        # Build both generated packaging modes, just like the XAML apps.
        @{ ShortName = 'reactor'; Kind = 'App' },
        @{ ShortName = 'reactor-mvu'; Kind = 'App' },
        @{ ShortName = 'reactor-navview'; Kind = 'App' },
        @{ ShortName = 'reactor-tabview'; Kind = 'App' },
        # Reactor single-file app: a .NET file-based app, i.e. a single <name>.cs
        # whose #: directives replace the .csproj, built with 'dotnet build <name>.cs'.
        @{ ShortName = 'reactor-singlefile'; Kind = 'FileBasedApp' }
    )

    foreach ($template in $projectTemplates) {
        if ($template.Kind -eq 'App') {
            Test-PackagingOptions -TemplateShortName $template.ShortName -Kind $template.Kind -WorkingRoot $workingRoot -Platforms $Platforms
            continue
        }
        foreach ($platform in $Platforms) {
            Test-WinUiProjectTemplate -TemplateShortName $template.ShortName -Kind $template.Kind -Platform $platform -WorkingRoot $workingRoot
        }
    }

    foreach ($testRunner in @('VSTest', 'Microsoft.Testing.Platform')) {
        foreach ($packaging in @('Packaged', 'Unpackaged')) {
            foreach ($platform in $Platforms) {
                Test-WinUiProjectTemplate -TemplateShortName 'winui-unittest' -Kind 'Test' -Platform $platform -WorkingRoot $workingRoot -TestRunner $testRunner -Packaging $packaging
            }
        }
    }

    Test-ItemTemplates -WorkingRoot $workingRoot -Platform $Platforms[0]

    # ─── Version parameter test scenarios ───
    Write-Step 'Running version parameter test scenarios...'

    # Scenario 1: Default (no version passed) — the '*' default makes the
    # add-package post actions pin each package to the latest stable version.
    $defaultPath = Join-Path -Path $workingRoot -ChildPath 'VersionDefault'
    New-ProjectFromTemplate -TemplateShortName 'winui' -ProjectName 'VersionDefault' -OutputPath $defaultPath -WorkingDirectory $workingRoot
    $defaultCsproj = Join-Path -Path $defaultPath -ChildPath 'VersionDefault.csproj'
    Assert-CsprojPackageVersionPinned -CsprojPath $defaultCsproj -PackageName 'Microsoft.WindowsAppSDK'
    Assert-CsprojPackageVersionPinned -CsprojPath $defaultCsproj -PackageName 'Microsoft.Windows.SDK.BuildTools'
    Assert-CsprojPackageVersionPinned -CsprojPath $defaultCsproj -PackageName 'Microsoft.Windows.SDK.BuildTools.WinApp'
    Add-Result -Template 'winui' -Platform 'N/A' -Step 'default version content' -Status 'Succeeded' -Path $defaultPath

    # Scenario 2: Pinned WindowsAppSDK version only
    $pinnedPath = Join-Path -Path $workingRoot -ChildPath 'VersionPinned'
    Invoke-DotnetCommand -Arguments @('new', 'winui', '-n', 'VersionPinned', '-o', $pinnedPath, '--wasdk-version', '1.7.250127002', '--force', '--no-update-check') -WorkingDirectory $workingRoot -Description 'create winui with pinned WASDK version'
    $pinnedCsproj = Join-Path -Path $pinnedPath -ChildPath 'VersionPinned.csproj'
    Assert-CsprojPackageVersion -CsprojPath $pinnedCsproj -PackageName 'Microsoft.WindowsAppSDK' -ExpectedVersion '1.7.250127002'
    Assert-CsprojPackageVersionPinned -CsprojPath $pinnedCsproj -PackageName 'Microsoft.Windows.SDK.BuildTools'
    Assert-CsprojPackageVersionPinned -CsprojPath $pinnedCsproj -PackageName 'Microsoft.Windows.SDK.BuildTools.WinApp'
    Add-Result -Template 'winui' -Platform 'N/A' -Step 'pinned version content' -Status 'Succeeded' -Path $pinnedPath

    # Scenario 3: All versions pinned
    $allPinnedPath = Join-Path -Path $workingRoot -ChildPath 'VersionAllPinned'
    Invoke-DotnetCommand -Arguments @('new', 'winui', '-n', 'VersionAllPinned', '-o', $allPinnedPath, '--wasdk-version', '1.7.250127002', '--build-tools-version', '10.0.26100.1742', '--winapp-version', '0.3.1', '--force', '--no-update-check') -WorkingDirectory $workingRoot -Description 'create winui with all versions pinned'
    $allPinnedCsproj = Join-Path -Path $allPinnedPath -ChildPath 'VersionAllPinned.csproj'
    Assert-CsprojPackageVersion -CsprojPath $allPinnedCsproj -PackageName 'Microsoft.WindowsAppSDK' -ExpectedVersion '1.7.250127002'
    Assert-CsprojPackageVersion -CsprojPath $allPinnedCsproj -PackageName 'Microsoft.Windows.SDK.BuildTools' -ExpectedVersion '10.0.26100.1742'
    Assert-CsprojPackageVersion -CsprojPath $allPinnedCsproj -PackageName 'Microsoft.Windows.SDK.BuildTools.WinApp' -ExpectedVersion '0.3.1'
    Add-Result -Template 'winui' -Platform 'N/A' -Step 'all pinned version content' -Status 'Succeeded' -Path $allPinnedPath

    # Scenario 4: Pre-release version string
    $preReleasePath = Join-Path -Path $workingRoot -ChildPath 'VersionPreRelease'
    Invoke-DotnetCommand -Arguments @('new', 'winui', '-n', 'VersionPreRelease', '-o', $preReleasePath, '--wasdk-version', '1.8.0-preview1', '--force', '--no-update-check') -WorkingDirectory $workingRoot -Description 'create winui with pre-release version'
    $preReleaseCsproj = Join-Path -Path $preReleasePath -ChildPath 'VersionPreRelease.csproj'
    Assert-CsprojPackageVersion -CsprojPath $preReleaseCsproj -PackageName 'Microsoft.WindowsAppSDK' -ExpectedVersion '1.8.0-preview1'
    Add-Result -Template 'winui' -Platform 'N/A' -Step 'pre-release version content' -Status 'Succeeded' -Path $preReleasePath

    # Scenario 5: Invalid version — scaffold succeeds but NuGet restore fails
    Write-Step 'Testing invalid version handling...'
    $invalidPath = Join-Path -Path $workingRoot -ChildPath 'VersionInvalid'
    Invoke-DotnetCommand -Arguments @('new', 'winui', '-n', 'VersionInvalid', '-o', $invalidPath, '--wasdk-version', 'not-a-version', '--force', '--no-update-check') -WorkingDirectory $workingRoot -Description 'create winui with invalid version'
    $invalidCsproj = Join-Path -Path $invalidPath -ChildPath 'VersionInvalid.csproj'
    Assert-CsprojPackageVersion -CsprojPath $invalidCsproj -PackageName 'Microsoft.WindowsAppSDK' -ExpectedVersion 'not-a-version'
    # Restore must fail because NuGet cannot parse an invalid version string
    $restoreFailed = $false
    $restoreOutput = $null
    $restoreText = $null
    try {
        Push-Location -Path $invalidPath
        $savedEAP = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $restoreOutput = & $dotnetPath restore $invalidCsproj 2>&1
        $restoreExitCode = $LASTEXITCODE
        $ErrorActionPreference = $savedEAP
        Pop-Location
        $restoreText = $restoreOutput -join "`n"

        if ($restoreExitCode -ne 0) {
            $restoreFailed = $true
        }
    }
    catch {
        $restoreFailed = $true
    }
    if (-not $restoreFailed) {
        throw "Expected restore to fail for invalid WASDK version 'not-a-version'"
    }
    $restoreText = $restoreOutput -join "`n"
    # Finds NU1105, MSB4181, NETSDK1004, etc.
    $errorCodes = @([regex]::Matches($restoreText, '\b(?:NU|NETSDK|MSB)\d{4,}\b') |
        ForEach-Object { $_.Value } |
        Select-Object -Unique)
    # The diagnostic NuGet emits for an unparseable version depends on the .NET SDK:
    #   SDK 8.0.424 / 9.0.317 : no error code; message "'not-a-version' is not a
    #                           valid version string."
    #   SDK 10.0.400          : MSB4181 — RestoreTask returns false without logging
    #                           the descriptive error, so no NU code surfaces at all.
    # Accept any of these shapes. The assertion that matters is that restore fails
    # (already enforced above); the code is a secondary signal, so a code appearing
    # must not short-circuit the descriptive-message fallback.
    $acceptedCodes = @('NU1105', 'MSB4181')
    $sawAcceptedCode = @($errorCodes | Where-Object { $acceptedCodes -contains $_ }).Count -gt 0
    if (-not $sawAcceptedCode -and $restoreText -notmatch 'not a valid version string') {
        throw "Expected an invalid-version restore failure ($($acceptedCodes -join ' / ') or 'not a valid version string'), got codes: $($errorCodes -join ', ')`n$restoreText"
    }
    Add-Result -Template 'winui' -Platform 'N/A' -Step 'invalid version: scaffold OK, restore fails' -Status 'Succeeded' -Path $invalidPath

    # Build (with --no-restore) should fail because restore never produced usable
    # assets for this project's target framework.
    $buildFailed = $false
    $buildOutput = $null
    try {
        Push-Location -Path $invalidPath
        $savedEAP = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $buildOutput = & $dotnetPath build $invalidCsproj --no-restore '-p:Configuration=Debug' '-p:Platform=x64' '-p:WindowsPackageType=None' 2>&1
        $buildExitCode = $LASTEXITCODE
        $ErrorActionPreference = $savedEAP
        Pop-Location
        if ($buildExitCode -ne 0) {
            $buildFailed = $true
        }
    }
    catch {
        $buildFailed = $true
    }
    if (-not $buildFailed) {
        throw "Expected build to fail for invalid WASDK version 'not-a-version'"
    }
    $buildText = $buildOutput -join "`n"
    # Which diagnostic surfaces depends on whether the failed restore left an
    # obj/project.assets.json behind:
    #   NETSDK1004 - no assets file at all (restore wrote nothing).
    #   NETSDK1005 - assets file exists but has no target for the project's TFM.
    #                This is what .NET SDK 10 produces: NuGet's RestoreTask fails
    #                (MSB4181) yet still writes a partial assets file.
    # Both mean the same thing here: restore did not produce usable assets.
    if ($buildText -notmatch 'NETSDK1004|NETSDK1005') {
        throw "Expected NETSDK1004 (assets file missing) or NETSDK1005 (assets file has no target for the TFM) for invalid WASDK version 'not-a-version', but got:`n$buildText"
    }
    Add-Result -Template 'winui' -Platform 'N/A' -Step 'invalid version: build fails without usable assets' -Status 'Succeeded' -Path $invalidPath

    # Scenario 6: Valid version format but nonexistent package
    $nonexistentPath = Join-Path -Path $workingRoot -ChildPath 'VersionNonexistent'
    Invoke-DotnetCommand -Arguments @('new', 'winui', '-n', 'VersionNonexistent', '-o', $nonexistentPath, '--wasdk-version', '99.99.99', '--force', '--no-update-check') -WorkingDirectory $workingRoot -Description 'create winui with nonexistent version'
    $nonexistentCsproj = Join-Path -Path $nonexistentPath -ChildPath 'VersionNonexistent.csproj'
    Assert-CsprojPackageVersion -CsprojPath $nonexistentCsproj -PackageName 'Microsoft.WindowsAppSDK' -ExpectedVersion '99.99.99'
    # Build should fail with NU1102 because NuGet can't find this package version
    $buildFailed = $false
    $buildOutput = $null
    try {
        Push-Location -Path $nonexistentPath
        $savedEAP = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $buildOutput = & $dotnetPath build $nonexistentCsproj '-p:Configuration=Debug' '-p:Platform=x64' '-p:WindowsPackageType=None' 2>&1
        $buildExitCode = $LASTEXITCODE
        $ErrorActionPreference = $savedEAP
        Pop-Location
        if ($buildExitCode -ne 0) {
            $buildFailed = $true
        }
    }
    catch {
        $buildFailed = $true
    }
    if (-not $buildFailed) {
        throw "Expected build to fail for nonexistent WASDK version 99.99.99"
    }
    $buildText = $buildOutput -join "`n"
    if ($buildText -notmatch 'NU1102') {
        throw "Expected NuGet error NU1102 (package not found) for nonexistent WASDK version 99.99.99, but got:`n$buildText"
    }
    Add-Result -Template 'winui' -Platform 'N/A' -Step 'nonexistent version: scaffold OK, build fails with NU1102' -Status 'Succeeded' -Path $nonexistentPath

    # Scenario 7: Unreachable NuGet source — scaffold succeeds but restore fails
    # Simulates a developer working offline (e.g. no Wi-Fi, airplane mode, or
    # misconfigured NuGet sources) where package feeds are unreachable. The
    # template engine creates the project files but the post-action restore
    # cannot reach any feed.
    Write-Step 'Testing unreachable NuGet source handling...'
    $unreachablePath = Join-Path -Path $workingRoot -ChildPath 'UnreachableSource'

    # Write a NuGet.config that points to a nonexistent local path and no other
    # sources, so restore has nowhere to fetch packages from.
    New-Item -ItemType Directory -Path $unreachablePath -Force | Out-Null
    $bogusNugetConfig = Join-Path -Path $unreachablePath -ChildPath 'NuGet.config'
    @(
        '<?xml version="1.0" encoding="utf-8"?>'
        '<configuration>'
        '  <packageSources>'
        '    <clear />'
        '    <add key="bogus" value="C:\nonexistent_feed_path" />'
        '  </packageSources>'
        '</configuration>'
    ) | Set-Content -Path $bogusNugetConfig -Encoding UTF8

    # Scaffold: dotnet new writes project files regardless of restore outcome.
    # The post-action restore will fail, but dotnet new still exits 0 and emits
    # the project files, so Invoke-DotnetCommand (which checks $LASTEXITCODE)
    # will not throw.
    Push-Location -Path $unreachablePath
    $savedEAP = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & $dotnetPath new winui -n UnreachableSource -o $unreachablePath --force --no-update-check 2>&1 | ForEach-Object { Write-Host $_ }
    $ErrorActionPreference = $savedEAP
    Pop-Location

    $unreachableCsproj = Join-Path -Path $unreachablePath -ChildPath 'UnreachableSource.csproj'
    if (-not (Test-Path -Path $unreachableCsproj)) {
        throw "Template scaffold did not produce a .csproj at '$unreachableCsproj'"
    }
    # The add-package post actions can't resolve a version offline, so the
    # references keep the '*' placeholder for a later restore.
    Assert-CsprojPackageVersion -CsprojPath $unreachableCsproj -PackageName 'Microsoft.WindowsAppSDK' -ExpectedVersion '*'
    Add-Result -Template 'winui' -Platform 'N/A' -Step 'unreachable source: scaffold produces files' -Status 'Succeeded' -Path $unreachablePath

    # Build should fail because no packages could be restored.
    $buildFailed = $false
    $buildOutput = $null
    try {
        Push-Location -Path $unreachablePath
        $savedEAP = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $buildOutput = & $dotnetPath build $unreachableCsproj '-p:Configuration=Debug' '-p:Platform=x64' '-p:WindowsPackageType=None' 2>&1
        $buildExitCode = $LASTEXITCODE
        $ErrorActionPreference = $savedEAP
        Pop-Location
        if ($buildExitCode -ne 0) {
            $buildFailed = $true
        }
    }
    catch {
        $buildFailed = $true
    }
    if (-not $buildFailed) {
        throw "Expected build to fail when NuGet sources are unreachable"
    }
    $buildText = $buildOutput -join "`n"
    # Expect NU1301 (unable to load source) or NU1102 (package not found) or
    # NETSDK1004/NETSDK1005 (restore never produced usable assets — 1004 when no
    # assets file was written, 1005 when a partial one was, as .NET SDK 10 does).
    if ($buildText -notmatch 'NU1301|NU1102|NETSDK1004|NETSDK1005') {
        throw "Expected NuGet resolution error (NU1301, NU1102, NETSDK1004, or NETSDK1005) when sources are unreachable, but got:`n$buildText"
    }
    Add-Result -Template 'winui' -Platform 'N/A' -Step 'unreachable source: build fails with NuGet error' -Status 'Succeeded' -Path $unreachablePath

    # Scenario 7b: Working NuGet source — restore resolves up-to-date packages
    # and the project builds successfully. Complements 7a by proving that when
    # pointed at valid feeds the default pins the latest stable packages and
    # produces a clean build.
    Write-Step 'Testing working NuGet source resolves packages and builds...'
    $workingSourcePath = Join-Path -Path $workingRoot -ChildPath 'WorkingSource'
    New-ProjectFromTemplate -TemplateShortName 'winui' -ProjectName 'WorkingSource' -OutputPath $workingSourcePath -WorkingDirectory $workingRoot

    $workingSourceCsproj = Join-Path -Path $workingSourcePath -ChildPath 'WorkingSource.csproj'

    # Verify the default pinned concrete versions
    Assert-CsprojPackageVersionPinned -CsprojPath $workingSourceCsproj -PackageName 'Microsoft.WindowsAppSDK'
    Assert-CsprojPackageVersionPinned -CsprojPath $workingSourceCsproj -PackageName 'Microsoft.Windows.SDK.BuildTools'

    # Explicit restore to confirm packages are fetched from the working feeds
    Invoke-DotnetCommand -Arguments @('restore', $workingSourceCsproj) -WorkingDirectory $workingSourcePath -Description 'restore with working NuGet source'

    # Verify the assets file was created (proves restore actually resolved packages)
    $assetsFile = Join-Path -Path $workingSourcePath -ChildPath 'obj\project.assets.json'
    if (-not (Test-Path -Path $assetsFile)) {
        throw "Expected project.assets.json after restore but file was not found at '$assetsFile'"
    }

    # Verify resolved packages are real versions (not still wildcards)
    $assetsJson = Get-Content -Path $assetsFile -Raw | ConvertFrom-Json
    $resolvedWasdk = $assetsJson.libraries.PSObject.Properties.Name | Where-Object { $_ -match '^Microsoft\.WindowsAppSDK/' }
    if (-not $resolvedWasdk) {
        throw "Microsoft.WindowsAppSDK was not resolved in project.assets.json"
    }
    Write-Step "Resolved: $resolvedWasdk"
    Add-Result -Template 'winui' -Platform 'N/A' -Step 'working source: restore resolves packages' -Status 'Succeeded' -Path $workingSourcePath

    # This is the only scenario that builds the default latest versions, so
    # it is what proves the latest published packages build cleanly (an early
    # warning for a bad WindowsAppSDK release). When the pipeline pins a specific
    # version to work around a broken latest, skip this build so the pinned run
    # can go green -- the real templates above already built against the pin.
    if ($script:windowsAppSdkVersion -eq '*') {
        Invoke-DotnetCommand -Arguments @('build', $workingSourceCsproj, '-p:Configuration=Debug', "-p:Platform=$($Platforms[0])", '-p:WindowsPackageType=None', '--no-restore') -WorkingDirectory $workingSourcePath -Description 'build with working NuGet source'
        Add-Result -Template 'winui' -Platform $Platforms[0] -Step 'working source: build succeeds' -Status 'Succeeded' -Path $workingSourceCsproj
    }
    else {
        Write-Step "WindowsAppSDK pinned to '$script:windowsAppSdkVersion'; skipping the default-wildcard 'latest builds' check."
        Add-Result -Template 'winui' -Platform 'N/A' -Step "working source: build skipped (pinned to $script:windowsAppSdkVersion)" -Status 'Skipped' -Path $workingSourceCsproj
    }

    Write-Step 'Version parameter test scenarios completed.'

    if ($appExecutables.Count -gt 0) {
        if ($SkipAppLaunch.IsPresent) {
            Write-Step 'SkipAppLaunch specified; WinUI apps were not started automatically.'
        }
        else {
            Launch-AppExecutables -TimeoutSeconds $RunTimeoutSeconds
        }
    }

    Write-Step 'All templates validated successfully.'
}
catch {
    $script:exitCode = 1
    Write-Error $_
}
finally {
    if ($null -ne $originalNugetPackages) {
        $env:NUGET_PACKAGES = $originalNugetPackages
    }
    else {
        Remove-Item Env:NUGET_PACKAGES -ErrorAction SilentlyContinue
    }

    Remove-Item Env:DOTNET_CLI_DO_NOT_USE_MSBUILD_SERVER -ErrorAction SilentlyContinue

    if (-not $KeepWorkingDirectory.IsPresent -and (Test-Path -Path $workingRoot)) {
        Write-Step "Cleaning up '$workingRoot'"
        Remove-Item -Path $workingRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    elseif ($KeepWorkingDirectory.IsPresent -and $workingRoot) {
        Write-Step "Preserving working directory at '$workingRoot'"
    }

    if ($results.Count -gt 0) {
        Write-Host "`nTemplate Validation Summary" -ForegroundColor Green
        $results | Format-Table Template, Platform, Step, Status, Path -AutoSize | Out-String | Write-Host
    }
}

exit $script:exitCode