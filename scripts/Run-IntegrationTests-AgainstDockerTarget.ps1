<#
.SYNOPSIS
    Runs SSH integration tests against a Docker target container.

.DESCRIPTION
    Builds the SSH test image from the Dockerfile in the Common-Automation repo
    (resolved as a sibling checkout next to this repo, skipped when the image already exists locally),
    then hands over to the run-ssh-integration-tests action's Run-SshIntegrationTests.ps1,
    which runs every *.Tests.ps1 file under Tests\Integration.DockerTarget\ directly on the host.

    CI runs the same script after building the image with a layer cache,
    so a local run and a CI run report and fail alike.

    Tests connect to the Docker container via SSH on localhost:2222 -
    the container lifecycle is managed by the test suite itself
    (e.g. Initialize-SshEnvironment.ps1 / BeforeAll).

    Requires Docker to be available and running.

.PARAMETER TestsRoot
    Root of the repo under test.

    Tests\Integration.DockerTarget\ must be a direct descendant.

    Defaults to the root of the repo this script is in.

    A repo that carries a checkout of this one passes its own root:
        <checkout>\scripts\Run-IntegrationTests-AgainstDockerTarget.ps1 `
            -TestsRoot <repo root>

.EXAMPLE
    .\Run-IntegrationTests-AgainstDockerTarget.ps1

.EXAMPLE
    <checkout>\scripts\Run-IntegrationTests-AgainstDockerTarget.ps1 `
        -TestsRoot <repo root>
#>

param(
    [string] $TestsRoot = (Split-Path -Parent $PSScriptRoot)
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. ([IO.Path]::Combine($PSScriptRoot, 'Get-SshTestImageName.ps1'))

# This script lives in scripts\, one level under the repo root.
#
# The folder holding every repo is one more level up:
# Common-Automation is checked out there, as a sibling of this repo.
#
$Script:RepoRoot = Split-Path -Parent $PSScriptRoot
$Script:ReposRoot = Split-Path -Parent $Script:RepoRoot

$Script:DockerfileDir = [IO.Path]::Combine(
    $Script:ReposRoot,
    'Common-Automation',
    '.github',
    'actions',
    'build-ssh-test-image')

if (-not (Test-Path -LiteralPath $Script:DockerfileDir)) {

    throw (
        "Common-Automation's build-ssh-test-image action not found at $Script:DockerfileDir. " +
        'Expected Common-Automation to be checked out as a sibling of this repo.')
}

# The name CI builds the image under, and the tests start containers from.
$Script:ImageName = Get-SshTestImageName `
    -ActionFile ([IO.Path]::Combine($Script:DockerfileDir, 'action.yml'))

# The runner CI uses, so a local run reports and fails as a CI run does.
$Script:SshTestRunner = [IO.Path]::Combine(
    $Script:RepoRoot,
    '.github',
    'actions',
    'run-ssh-integration-tests',
    'Run-SshIntegrationTests.ps1')

# ---------------------------------------------------------------------------
# Verify Docker is available.
# ---------------------------------------------------------------------------

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw 'docker is not available. Install Docker Desktop and ensure it is running.'
}

# ---------------------------------------------------------------------------
# Build the SSH test image if it is not already present locally.
#
#   CI pre-builds it via the build-ssh-test-image action with GHA layer caching.
#
#   Locally the build runs once and the image is reused on subsequent runs.
# ---------------------------------------------------------------------------

$existingImage = docker images -q $Script:ImageName 2>&1
if ($existingImage) {

    Write-Host `
        "SSH test image $Script:ImageName already present - skipping build." `
        -ForegroundColor Cyan
}
else {

    Write-Host `
        "Building SSH test image $Script:ImageName ..." `
        -ForegroundColor Cyan

    docker build -t $Script:ImageName $Script:DockerfileDir

    if ($LASTEXITCODE -ne 0) {
        throw "Failed to build Docker image '$Script:ImageName'."
    }
}

# ---------------------------------------------------------------------------
# Run the integration tests directly on the host.
#
#   Tests manage the container lifecycle themselves via BeforeAll/AfterAll.
# ---------------------------------------------------------------------------

& $Script:SshTestRunner -TestsRoot $TestsRoot

# The runner ends through exit,
# which hands its code back here and lets this script carry on.
#
# Passing it on is what makes a failed run fail this script.
#
exit $LASTEXITCODE
