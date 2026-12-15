# Closes a run of test files in containers:
# names the files with failed tests
# and, apart from them, the files whose run could not happen.
#
# Returns the exit code the runner ends with:
# 0 when every file passed, 1 otherwise.
#
#   Only a container's exit code reaches the host.
#
#   Each container lists its own failures where its output ends,
#   so the names are what this can add.
#
#   The two kinds are kept apart because they call for different fixes:
#   a failed test is in the code under test,
#   a run that could not happen is in Docker, the network or the runner itself.
#
#   Either one fails the run:
#   a file that did not run proves nothing.
#
#   ExitCodesByName maps each test file's name to the exit code its container ended on,
#   in run order.
#
#   Depends on Get-ContainerRunContract being dot-sourced into the same scope.
#
function Write-ContainerRunSummary {

    [OutputType([int])]
    param(
        [System.Collections.IDictionary] $ExitCodesByName
    )

    $passedExitCode = 0
    $testsFailedExitCode = (Get-ContainerRunContract).TestsFailedExitCode

    # Pester's own marker for a failure,
    # and a different one for a run that never got as far as a test result.
    $failureMarker = '[-]'
    $couldNotRunMarker = '[!]'
    $entryIndent = '  '

    $failedNames = @(
        $ExitCodesByName.Keys |
            Where-Object { $ExitCodesByName[$_] -eq $testsFailedExitCode }
    )

    # Every other non-zero code:
    # the script's own could-not-run code,
    # Docker's codes for a container it could not start,
    # or an error nothing caught.
    $couldNotRunNames = @(
        $ExitCodesByName.Keys |
            Where-Object { $ExitCodesByName[$_] -notin $passedExitCode, $testsFailedExitCode }
    )

    Write-Host ''

    if ($failedNames.Count -eq 0 `
            -and $couldNotRunNames.Count -eq 0) {

        Write-Host `
            'All integration tests passed.' `
            -ForegroundColor Green

        return 0
    }

    if ($failedNames.Count -gt 0) {

        Write-Host `
            "$($failedNames.Count) integration test file(s) failed:" `
            -ForegroundColor Red

        foreach ($name in $failedNames) {

            Write-Host `
                "$entryIndent$failureMarker $name" `
                -ForegroundColor Red
        }
    }

    if ($couldNotRunNames.Count -gt 0) {

        Write-Host `
            "$($couldNotRunNames.Count) integration test file(s) could not run:" `
            -ForegroundColor Red

        foreach ($name in $couldNotRunNames) {

            Write-Host `
                "$entryIndent$couldNotRunMarker $name (exit code $($ExitCodesByName[$name]))" `
                -ForegroundColor Red
        }
    }

    return 1
}
