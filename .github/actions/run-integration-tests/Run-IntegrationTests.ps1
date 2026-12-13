<#
.SYNOPSIS
    Runs integration tests in Docker containers.

.DESCRIPTION
    Canonical implementation for the Infrastructure-* polyrepo family.
    Called by the run-integration-tests composite action in CI, and by the
    root-level Run-IntegrationTests.ps1 wrapper for local dev.

    Each *.Tests.ps1 file found under <TestsRoot>\Tests\Integration.DockerHost\
    is run in its own mcr.microsoft.com/powershell container so integration
    tests never affect the host environment.

    Local and CI runs use this same script,
    so behaviour is identical in both environments.

    Also injects the shared Module.Tests.ps1 from this action directory, which
    verifies that every FunctionsToExport entry is callable after Import-Module.

    Uses the same module-directory convention as the unit test runner: a direct
    subdirectory of TestsRoot whose name matches its .psd1.

    Any RequiredModules declared in the manifest
    are installed from PSGallery inside the container
    before the import is attempted.

    Requires Docker to be available and running.

    On Windows use Docker Desktop with Linux containers;
    on Linux Docker must be installed on the host.

    Integration tests run under PowerShell 7 only.

    The mcr.microsoft.com/powershell image is Linux-based;
    PowerShell 5.1 is Windows-only and has no Docker image.

    Unit tests cover 5.1 compatibility via ci-powershell.yml on windows-latest.

.PARAMETER TestsRoot
    Root directory of the repo under test.

    Tests\Integration.DockerHost\ must be a direct descendant.

.PARAMETER DockerImage
    Docker image to run tests in.

    Defaults to mcr.microsoft.com/powershell:latest.

    Repos whose tests require system packages (e.g. openssh-server) that are
    not available in the default image can pin a specific Ubuntu variant here,
    e.g. mcr.microsoft.com/powershell:ubuntu-22.04.

.EXAMPLE
    .\Run-IntegrationTests.ps1 `
        -TestsRoot C:\a_Code\Infrastructure-Secrets

.EXAMPLE
    .\Run-IntegrationTests.ps1 `
        -TestsRoot C:\a_Code\Infrastructure-Vm-Users `
        -DockerImage mcr.microsoft.com/powershell:ubuntu-22.04
#>

param(
    [string] $TestsRoot = $PSScriptRoot,
    [string] $DockerImage = 'mcr.microsoft.com/powershell:latest',

    # Pre-discovered by the workflow scan step to avoid scanning twice.
    #
    # Comma-separated absolute paths; empty string triggers internal discovery.
    #
    [string] $TestFilePaths  = '',

    # Pre-discovered module directory name from the workflow scan step.
    #
    # Empty string triggers internal detection.
    #
    [string] $ModuleDirName  = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. ([IO.Path]::Combine($PSScriptRoot, '..', 'lib', 'Find-ModuleDirectory.ps1'))

# ---------------------------------------------------------------------------
# Pure helper functions.
# ---------------------------------------------------------------------------

# Splits a comma-separated list of absolute paths into FileInfo objects,
# dropping any empty entries produced by consecutive commas.
function ConvertTo-TestFileInfos {
    param([string] $CsvPaths)

    $items = @($CsvPaths `
        -split ',' |
        Where-Object { $_ } |
        ForEach-Object { [System.IO.FileInfo]$_ })

    # Unary comma prevents PowerShell from unrolling a single-element or empty
    # array when the caller assigns the return value without @() wrapping.
    , $items
}

# Converts an absolute host path to its /repo/-prefixed container equivalent,
# normalising backslashes to forward slashes for Linux container paths.
function Get-ContainerRelativePath {
    param(
        [string] $ResolvedRoot,
        [System.IO.FileInfo] $File
    )

    $rel = $File.
        FullName.
        Substring($ResolvedRoot.Length).
        TrimStart([IO.Path]::DirectorySeparatorChar)

    "/repo/$($rel.Replace('\', '/'))"
}

# Builds the script one container runs: install Pester, run one test file,
# list what failed, and exit 1 on any failure.
#
#   Every path is a container path.
#
#   ActionsLibPath is where the caller mounts .github\actions\lib,
#   which holds the failure functions the script loads.
#
#   ModuleTestsRoot, when given, tells the shared Module.Tests.ps1 where the
#   module is.
#
function New-ContainerPesterScript {
    param(
        [string] $TestPath,
        [string] $ActionsLibPath,
        [string] $ModuleTestsRoot = ''
    )

    $moduleTestsRootLine = ''

    if ($ModuleTestsRoot) {
        $moduleTestsRootLine = "`$env:MODULE_TESTS_ROOT = '$ModuleTestsRoot'"
    }

    # The here-string expands the parameters here, on the host.
    #
    # Variables prefixed with a backtick
    # are left for the container's PowerShell session to evaluate.
    @"
Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser -Force -SkipPublisherCheck
Import-Module Pester -MinimumVersion 5.0
. '$ActionsLibPath/Get-PesterFailureCount.ps1'
. '$ActionsLibPath/Write-PesterFailureRecap.ps1'
$moduleTestsRootLine
`$config = New-PesterConfiguration
`$config.Run.Path         = '$TestPath'
`$config.Output.Verbosity = 'Detailed'
`$config.Run.PassThru     = `$true
`$result = Invoke-Pester -Configuration `$config
Write-PesterFailureRecap -Result `$result
if ((Get-PesterFailureCount -Result `$result) -gt 0) { exit 1 }
"@
}

# ---------------------------------------------------------------------------
# Main execution - skipped when dot-sourced for unit testing.
# ---------------------------------------------------------------------------

if ($MyInvocation.InvocationName -ne '.') {

# ---------------------------------------------------------------------------
# Verify Docker is available.
# ---------------------------------------------------------------------------

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Error 'docker is not available. Install Docker Desktop and ensure it is running.'
}

# ---------------------------------------------------------------------------
# Discover integration test files.
#   When called from the workflow, pre-discovered values are passed in via
#   $TestFilePaths and $ModuleDirName to avoid repeating the filesystem scan.
#   When called directly (e.g. local dev), both params are empty and discovery
#   runs here as before.
# ---------------------------------------------------------------------------

$integrationDir = [IO.Path]::Combine(
    $TestsRoot,
    'Tests',
    'Integration.DockerHost')

$testFiles = $TestFilePaths `
    ? (ConvertTo-TestFileInfos `
        -CsvPaths $TestFilePaths) `
    : @(Get-ChildItem `
        -Path $integrationDir `
        -Filter '*.Tests.ps1' `
        -Recurse `
        -ErrorAction SilentlyContinue)

# ---------------------------------------------------------------------------
# Run each test file in its own container.
#   The repo root is mounted at /repo inside the container. Pester is
#   installed inside the container by each test run - it is not present
#   in the base image. This matches the CI environment exactly.
# ---------------------------------------------------------------------------

# Resolve to an absolute path so the Docker volume mount is unambiguous.
$resolvedRoot = (Resolve-Path $TestsRoot).Path

# ---------------------------------------------------------------------------
# Detect module directory for the shared registration test.
#   Same convention as the unit test runner: a direct subdirectory of
#   TestsRoot whose name matches a .psd1 inside it.
# ---------------------------------------------------------------------------

$moduleDir = $ModuleDirName `
    ? [System.IO.DirectoryInfo][IO.Path]::Combine($TestsRoot, $ModuleDirName) `
    : (Find-ModuleDirectory -RootPath $TestsRoot)

$sharedIntegrationTest = [IO.Path]::Combine($PSScriptRoot, 'Module.Tests.ps1')
$resolvedActionDir = (Resolve-Path $PSScriptRoot).Path

# The functions every test runner shares. Mounted into each container, so the
# script it runs can list what failed and judge the run as the other runners do.
$resolvedActionsLibDir  = (Resolve-Path ([IO.Path]::Combine($PSScriptRoot, '..', 'lib'))).Path
$containerActionsLibDir = '/actions-lib'

$hasSharedTest = $moduleDir `
    -and (Test-Path $sharedIntegrationTest)

if (-not $testFiles `
        -and -not $hasSharedTest) {

    Write-Host `
        "No integration test files found under $integrationDir." `
        -ForegroundColor Yellow

    exit 0
}

# Each container lists its own failures where its output ends. Only its exit
# code reaches the host, so the names kept here are what the closing lines of
# the run can say about what failed.
$failedFileNames = [System.Collections.Generic.List[string]]::new()

foreach ($file in $testFiles) {

    $containerPath = Get-ContainerRelativePath `
        -ResolvedRoot $resolvedRoot `
        -File $file

    Write-Host ''
    Write-Host `
        "---- $($file.Name) ----" `
        -ForegroundColor Cyan

    $command = New-ContainerPesterScript `
        -TestPath $containerPath `
        -ActionsLibPath $containerActionsLibDir

    docker run --rm `
        --volume "${resolvedRoot}:/repo" `
        --volume "${resolvedActionsLibDir}:${containerActionsLibDir}" `
        $DockerImage `
        pwsh -Command $command

    if ($LASTEXITCODE -ne 0) {

        Write-Host `
            "$($file.Name) FAILED" `
            -ForegroundColor Red

        $failedFileNames.Add($file.Name)
    }
}

# ---------------------------------------------------------------------------
# Run the shared module exports integration test if a module dir was detected.
#   Mounted at /shared inside the container so it is independent of the repo
#   layout. MODULE_TESTS_ROOT points to the module directory inside /repo.
# ---------------------------------------------------------------------------

if ($hasSharedTest) {

    $moduleContainerRoot = "/repo/$($moduleDir.Name)"

    Write-Host ''
    $sharedTestName = 'Module.Tests.ps1 (shared)'

    Write-Host `
        "---- $sharedTestName ----" `
        -ForegroundColor Cyan

    $command = New-ContainerPesterScript `
        -TestPath '/shared/Module.Tests.ps1' `
        -ActionsLibPath  $containerActionsLibDir `
        -ModuleTestsRoot $moduleContainerRoot

    docker run --rm `
        --volume "${resolvedRoot}:/repo" `
        --volume "${resolvedActionDir}:/shared" `
        --volume "${resolvedActionsLibDir}:${containerActionsLibDir}" `
        $DockerImage `
        pwsh -Command $command

    if ($LASTEXITCODE -ne 0) {

        Write-Host `
            "$sharedTestName FAILED" `
            -ForegroundColor Red

        $failedFileNames.Add($sharedTestName)
    }
}

Write-Host ''

if ($failedFileNames.Count -gt 0) {

    Write-Host `
        "$($failedFileNames.Count) integration test file(s) failed:" `
        -ForegroundColor Red

    foreach ($failedFileName in $failedFileNames) {

        Write-Host `
            "  [-] $failedFileName" `
            -ForegroundColor Red
    }

    exit 1
}

Write-Host `
    'All integration tests passed.' `
    -ForegroundColor Green

} # end if ($MyInvocation.InvocationName -ne '.')
