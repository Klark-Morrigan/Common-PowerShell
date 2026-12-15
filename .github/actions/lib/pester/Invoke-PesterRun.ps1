# Runs Pester over the given paths, lists what failed,
# and returns how many things failed.
#
# The one way every test runner here runs its tests,
# so they all load the same Pester, report alike and judge a run alike.
#
#   Returns the count of failed tests, failed setup or teardown blocks and test files that did not load:
#   zero means the run passed.
#
#   RunRoot and ReportRoot are for a run that sees the repo somewhere other
#   than its reader does, such as a run inside a container:
#   where the run sees the repo, and where the reader has it.
#
#   Given both, the failures are reported at paths the reader can open.
#
#   Depends on every function in this folder, and on Format-GitHubErrorAnnotation,
#   being dot-sourced into the same scope.
#
function Invoke-PesterRun {

    [OutputType([int])]
    param(
        [string[]] $Path,
        [string] $TestResultPath = '',
        [string] $RunRoot = '',
        [string] $ReportRoot = ''
    )

    $pester = Install-RequiredPester

    # By its path, so no other installed copy can be the one that loads.
    Import-Module -Name $pester.Path

    $config = New-PesterConfiguration
    $config.Run.Path = $Path

    # Without PassThru, Invoke-Pester returns nothing, and no failure can be read.
    $config.Run.PassThru = $true
    $config.Output.Verbosity = 'Detailed'

    # Pester's own GitHub annotations name no file or line;
    # the ones written below do, and both sets together would show every failure twice.
    $config.Output.CIFormat = 'None'

    if ($TestResultPath) {
        $config.TestResult.Enabled = $true
        $config.TestResult.OutputPath = $TestResultPath
    }

    $result = Invoke-Pester -Configuration $config

    $failures = Get-PesterFailures `
        -Result $result `
        -RunRoot $RunRoot `
        -ReportRoot $ReportRoot

    # Ahead of the recap, so the recap still closes the log.
    if ($env:GITHUB_ACTIONS -eq 'true') {
        Write-PesterFailureAnnotations -Failures $failures
    }

    Write-PesterFailureRecap -Failures $failures

    if ($failures.Count -eq 0 `
            -and $result.TotalCount -eq 0) {

        # A run with no test ends like a passing one, so it is told apart here.
        Write-Host `
            'No tests ran: every test file loaded, and none of them holds a test.' `
            -ForegroundColor Yellow
    }

    return $failures.Count
}
