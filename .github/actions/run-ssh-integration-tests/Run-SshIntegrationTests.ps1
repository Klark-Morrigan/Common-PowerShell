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
    .\Run-SshIntegrationTests.ps1 -TestsRoot C:\a_Code\Infrastructure-Secrets
#>

param(
    [string] $TestsRoot = (Get-Location).Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Functions every action shares, one per file under ..\lib\.
#
# Those under ..\lib\pester\ are how every test runner runs Pester;
# the loop loads the whole folder,
# so a function added there needs no line here.
# ---------------------------------------------------------------------------

$sharedLibDir = [IO.Path]::Combine($PSScriptRoot, '..', 'lib')

. ([IO.Path]::Combine($sharedLibDir, 'Format-GitHubErrorAnnotation.ps1'))

$pesterFunctionFiles = Get-ChildItem `
    -LiteralPath ([IO.Path]::Combine($sharedLibDir, 'pester')) `
    -Filter '*.ps1'

foreach ($pesterFunctionFile in $pesterFunctionFiles) {
    . $pesterFunctionFile.FullName
}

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
