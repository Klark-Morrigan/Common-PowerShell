<#
.SYNOPSIS
    Runs the SSH integration tests of a PowerShell repo.

.DESCRIPTION
    Called by the run-ssh-integration-tests composite action in CI,
    and by the scripts\Run-IntegrationTests-AgainstDockerTarget.ps1 wrapper for local dev.

    Installs the pinned Pester version when it is missing,
    then runs every *.Tests.ps1 file under <TestsRoot>\Tests\Integration.DockerTarget\ on the host.

    The tests connect over SSH to a container whose lifecycle they manage themselves,
    so the SSH test image must already be built.

    The run ends with a list of everything that failed,
    and fails on a failed test, a throwing BeforeAll or AfterAll, and a test file that does not load.

    A repo with no such tests passes.

.PARAMETER TestsRoot
    Root directory of the repo under test.

    Tests\Integration.DockerTarget\ must be a direct descendant.

.EXAMPLE
    .\Run-SshIntegrationTests.ps1 `
        -TestsRoot C:\a_Code\Infrastructure-Secrets
#>

param(
    # Mandatory: without a repo to test, a run would find nothing and pass.
    [Parameter(Mandatory)]
    [string] $TestsRoot
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. ([IO.Path]::Combine($PSScriptRoot, '..', 'lib', 'Import-PesterRunnerFunctions.ps1'))

$integrationDir = [IO.Path]::Combine(
    $TestsRoot,
    'Tests',
    'Integration.DockerTarget')

if (-not (Test-Path -LiteralPath $integrationDir)) {

    Write-Host `
        "No Tests\Integration.DockerTarget\ directory found under $TestsRoot - nothing to run." `
        -ForegroundColor Yellow

    exit 0
}

$failureCount = Invoke-PesterRun -Path $integrationDir

if ($failureCount -gt 0) {
    exit 1
}
exit 0
