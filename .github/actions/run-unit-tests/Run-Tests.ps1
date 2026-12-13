<#
.SYNOPSIS
    Runs unit tests for a PowerShell repo.

.DESCRIPTION
    Called by the run-unit-tests composite action in CI,
    and by the scripts\Run-Tests.ps1 wrapper for local dev,
    so a local run and a CI run behave alike.

    Installs the pinned Pester version when it is missing,
    then runs every *.Tests.ps1 file found under <TestsRoot>\Tests\, excluding:
    - Tests\Integration.DockerHost\ - tests run inside a Docker container
      (see run-integration-tests action).
    - Tests\Integration.DockerTarget\ - tests run on the host and connect via SSH to a Docker container
      (see run-ssh-integration-tests action).

    The run ends with a list of everything that failed,
    and fails on a failed test, a throwing BeforeAll or AfterAll, and a test file that does not load.

    A repo with no tests passes.

    Also injects the shared Module.Tests.ps1 from this action directory,
    which verifies that every Public\*.ps1 file is registered in the module manifest and psm1.

    Requires the repo to follow the convention:
    a single subdirectory whose name matches its .psd1
    (e.g. Common.PowerShell\Common.PowerShell.psd1).

    If no such directory is found,
    the shared test is skipped, and the run says so.

.PARAMETER TestsRoot
    Root directory of the repo under test.

    Tests\ must be a direct child.

.PARAMETER LogPath
    When set, every output stream of the run is redirected into this file instead of the console,
    and old logs in the same directory are pruned (see -LogRetention).

    Redirecting inside the script keeps the caller's command line a single bare invocation
    with no redirection operator,
    which is the only shape an automated permission resolver can auto-allow.

    Point this at a DEDICATED directory, not a shared TEMP root,
    or the retention sweep will also consider neighbouring matching files.

.PARAMETER LogRetention
    Most-recent log files to keep in the -LogPath directory after each run.

    0 disables pruning.

    Ignored unless -LogPath is set.

.PARAMETER LogRetentionFilter
    Wildcard the retention sweep matches log files against.

    Narrow this when -LogPath shares a directory with unrelated files.

    Ignored unless -LogPath is set.

.EXAMPLE
    .\Run-Tests.ps1 `
        -TestsRoot C:\a_Code\Infrastructure-Secrets

.EXAMPLE
    .\Run-Tests.ps1 `
        -TestsRoot C:\a_Code\Infrastructure-Wsl `
        -LogPath C:\Temp\ps-tests\wsl.log

    Runs silently, capturing all output to wsl.log
    and keeping the 10 most recent *.log files in C:\Temp\ps-tests.
#>

param(
    [string] $TestsRoot = $PSScriptRoot,

    [string] $LogPath,

    [int] $LogRetention = 10,

    [string] $LogRetentionFilter = '*.log'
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

. ([IO.Path]::Combine($sharedLibDir, 'Find-ModuleDirectory.ps1'))
. ([IO.Path]::Combine($sharedLibDir, 'Format-GitHubErrorAnnotation.ps1'))

$pesterFunctionFiles = Get-ChildItem `
    -LiteralPath ([IO.Path]::Combine($sharedLibDir, 'pester')) `
    -Filter '*.ps1'

foreach ($pesterFunctionFile in $pesterFunctionFiles) {
    . $pesterFunctionFile.FullName
}

# ---------------------------------------------------------------------------
# This action's own functions, one per file under lib\.
#
# They take sibling-file paths as parameters rather than deriving them from $PSScriptRoot,
# which inside a function dot-sourced from lib\ would resolve to lib\.
# ---------------------------------------------------------------------------

. ([IO.Path]::Combine($PSScriptRoot, 'lib', 'Get-UnitTestFiles.ps1'))
. ([IO.Path]::Combine($PSScriptRoot, 'lib', 'Invoke-UnitTestRun.ps1'))
. ([IO.Path]::Combine($PSScriptRoot, 'lib', 'Limit-TestLogRetention.ps1'))

# ---------------------------------------------------------------------------
# Main execution - skipped when dot-sourced.
# ---------------------------------------------------------------------------

if ($MyInvocation.InvocationName -ne '.') {

    # Resolved here, where $PSScriptRoot is the action directory,
    # then injected into the helpers (which live under lib\ and cannot derive them safely).
    $sharedModuleTest = [IO.Path]::Combine($PSScriptRoot, 'Module.Tests.ps1')

    # run-unit-tests -> actions -> .github -> <repo root> -> module Public dir.
    $retainedItemHelper = [IO.Path]::Combine(
        $PSScriptRoot,
        '..',
        '..',
        '..',
        'Common.PowerShell',
        'Public',
        'Limit-RetainedItem.ps1')

    if ($LogPath) {

        # Self-logging mode.
        #
        # Redirect every stream of the run into $LogPath here, inside the script,
        # so the CALLER's command stays a single bare `& '...Run-Tests.ps1' -TestsRoot ... -LogPath ...`
        # with no redirection operator.
        #
        # That bare shape is the only one a command-permission resolver
        # can safely auto-allow, so repeated runs stop prompting.
        #
        # The captured log is read back afterwards (e.g. by read-log-tail).
        #
        $logDirectory = Split-Path -Parent $LogPath
        if ($logDirectory `
                -and -not (Test-Path -LiteralPath $logDirectory)) {

            New-Item `
                -ItemType Directory `
                -Path $logDirectory `
                -Force |
                Out-Null
        }

        # The assignment takes the count off the output
        # before the redirect can send it to the file with everything else.
        #
        # It is script-scoped so that it outlives the block the redirect needs.
        #
        & {

            $script:FailureCount = Invoke-UnitTestRun `
                -TestsRoot $TestsRoot `
                -SharedModuleTestPath $sharedModuleTest
        } *> $LogPath

        Limit-TestLogRetention `
            -LogDirectory $logDirectory `
            -Filter $LogRetentionFilter `
            -MaxItems $LogRetention `
            -RetainedItemHelperPath $retainedItemHelper

        # One concise line to the console (the only output the caller sees in log mode),
        # so pass/fail is known without opening the log.
        Write-Host "Unit tests complete - $script:FailureCount failed. Log: $LogPath"
    }
    else {

        $script:FailureCount = Invoke-UnitTestRun `
            -TestsRoot $TestsRoot `
            -SharedModuleTestPath $sharedModuleTest
    }

    if ($script:FailureCount -gt 0) {
        exit 1
    }
    exit 0
}
