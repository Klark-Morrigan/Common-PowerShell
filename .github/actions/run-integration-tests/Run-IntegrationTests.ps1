<#
.SYNOPSIS
    Runs integration tests in Docker containers.

.DESCRIPTION
    Called by the run-integration-tests composite action in CI,
    and by the scripts\Run-IntegrationTests-InDocker.ps1 wrapper for local dev,
    so a local run and a CI run behave alike.

    Each *.Tests.ps1 file found under <TestsRoot>\Tests\Integration.DockerHost\ is run in its own container,
    so integration tests never affect the host environment, or each other.

    Also injects the shared ModuleExports.Tests.ps1 from this action directory,
    which verifies that every FunctionsToExport entry is callable after Import-Module.

    Uses the same module-directory convention as the unit test runner:
    a direct subdirectory of TestsRoot whose name matches its .psd1.

    Any RequiredModules declared in the manifest
    are installed from PSGallery inside the container
    before the import is attempted.

    Pester is installed once, on the host, at the pinned version, and mounted into every container,
    so no container downloads it.

    Each container's output ends with a list of everything that failed in it.

    The run then closes by naming the test files with failures
    and, apart from them, the test files whose run could not happen at all
    (a container that did not start, a run that broke before any test result).

    Either kind fails the run.

    A test file that loads and holds no test passes.

    Requires Docker to be available and running.

    On Windows use Docker Desktop with Linux containers;
    on Linux Docker must be installed on the host.

.PARAMETER TestsRoot
    Root directory of the repo under test.

    Tests\Integration.DockerHost\ must be a direct descendant.

.PARAMETER DockerImage
    Docker image to run tests in.

    Defaults to mcr.microsoft.com/powershell:latest.

    Repos whose tests require system packages (e.g. openssh-server) that are not available in the default image
    can pin a specific Ubuntu variant here,
    e.g. mcr.microsoft.com/powershell:ubuntu-22.04.

.PARAMETER TestFilePaths
    Comma-separated absolute paths of the test files,
    when the workflow's scan step has already found them.

    Empty makes this script look for them itself.

.PARAMETER ModuleDirName
    Name of the module directory,
    when the workflow's scan step has already found it.

    Empty makes this script look for it itself.

.EXAMPLE
    .\Run-IntegrationTests.ps1 `
        -TestsRoot C:\a_Code\Infrastructure-Secrets

.EXAMPLE
    .\Run-IntegrationTests.ps1 `
        -TestsRoot C:\a_Code\Infrastructure-Vm-Users `
        -DockerImage mcr.microsoft.com/powershell:ubuntu-22.04
#>

param(
    # Mandatory: without a repo to test, a run would find nothing and pass.
    [Parameter(Mandatory)]
    [string] $TestsRoot,

    [string] $DockerImage = 'mcr.microsoft.com/powershell:latest',
    [string] $TestFilePaths = '',
    [string] $ModuleDirName = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Functions every action shares, one per file under ..\lib\.
$sharedLibDir = [IO.Path]::Combine($PSScriptRoot, '..', 'lib')

. ([IO.Path]::Combine($sharedLibDir, 'Find-ModuleDirectory.ps1'))
. ([IO.Path]::Combine($sharedLibDir, 'Import-PesterRunnerFunctions.ps1'))

# ---------------------------------------------------------------------------
# This action's own functions, one per file under lib\.
# ---------------------------------------------------------------------------

$ownFunctionFiles = Get-ChildItem `
    -LiteralPath ([IO.Path]::Combine($PSScriptRoot, 'lib')) `
    -Filter '*.ps1'

foreach ($ownFunctionFile in $ownFunctionFiles) {
    . $ownFunctionFile.FullName
}

# ---------------------------------------------------------------------------
# Verify Docker is available.
# ---------------------------------------------------------------------------

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Error 'docker is not available. Install Docker Desktop and ensure it is running.'
}

# ---------------------------------------------------------------------------
# Find the test files and the module directory.
#
#   The workflow's scan step has usually found both and passes them in,
#   which saves a second scan.
#
#   A direct call passes neither.
# ---------------------------------------------------------------------------

$integrationDir = [IO.Path]::Combine(
    $TestsRoot,
    'Tests',
    'Integration.DockerHost')

$testFiles = $TestFilePaths `
    ? (ConvertTo-TestFileInfos -CsvPaths $TestFilePaths) `
    : @(Get-ChildItem `
        -Path $integrationDir `
        -Filter '*.Tests.ps1' `
        -Recurse `
        -ErrorAction SilentlyContinue)

$moduleDir = $ModuleDirName `
    ? [System.IO.DirectoryInfo][IO.Path]::Combine($TestsRoot, $ModuleDirName) `
    : (Find-ModuleDirectory -RootPath $TestsRoot)

$sharedTestFileName = 'ModuleExports.Tests.ps1'

if (-not $moduleDir) {

    Write-Host `
        "No module folder found under $TestsRoot - skipping the shared module exports test." `
        -ForegroundColor DarkGray
}

# Resolved to an absolute path so the Docker volume mount is unambiguous.
$resolvedRoot = (Resolve-Path $TestsRoot).Path

$runs = Get-ContainerTestRuns `
    -TestFiles $testFiles `
    -ResolvedRoot $resolvedRoot `
    -SharedTestFileName $sharedTestFileName `
    -ModuleDirName ($moduleDir ? $moduleDir.Name : '')

if ($runs.Count -eq 0) {

    Write-Host `
        "No integration test files found under $integrationDir." `
        -ForegroundColor Yellow

    exit 0
}

# ---------------------------------------------------------------------------
# Mount what every container reads.
#
#   Pester is installed once, here on the host, and mounted into every container.
# ---------------------------------------------------------------------------

$pester = Install-RequiredPester

# This action's own copy of the module, whichever repo is under test.
$commonPowerShellDir = [IO.Path]::Combine($PSScriptRoot, '..', '..', '..', 'Common.PowerShell')

$mounts = New-ContainerMounts `
    -RepoRoot $resolvedRoot `
    -SharedTestsDir (Resolve-Path $PSScriptRoot).Path `
    -ActionsLibDir (Resolve-Path $sharedLibDir).Path `
    -CommonPowerShellDir (Resolve-Path $commonPowerShellDir).Path `
    -Pester $pester

# What every container shares, first: the place to look when a file could not run.
Write-Host (
    "Running $($runs.Count) test file(s) in $DockerImage, " +
        "with Pester $($pester.Version) from $($pester.ModuleBase).") `
    -ForegroundColor Cyan

# ---------------------------------------------------------------------------
# Run each test file in a container of its own, then close on the summary.
# ---------------------------------------------------------------------------

$exitCodesByName = [ordered]@{}

foreach ($run in $runs) {

    Write-Host ''

    Write-Host `
        "---- $($run.Name) ----" `
        -ForegroundColor Cyan

    $exitCodesByName[$run.Name] = Invoke-ContainerTestRun `
        -TestPath $run.TestPath `
        -DockerImage $DockerImage `
        -Mounts $mounts `
        -ModuleTestsRoot $run.ModuleTestsRoot
}

exit (Write-ContainerRunSummary -ExitCodesByName $exitCodesByName)
