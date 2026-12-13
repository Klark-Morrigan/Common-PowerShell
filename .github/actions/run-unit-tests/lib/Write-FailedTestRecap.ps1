# Lists every failed test at the end of the run.
#
#   Pester prints a failure where it happens, between thousands of passing
#   lines, and closes on counts alone.
#
#   The end of the log is where a reader
#   looks first, so the name, location and error of each failure go there.
#
#   FailedTests takes Pester's test objects (the Failed list of a run result).
function Write-FailedTestRecap {
    param(
        [object[]] $FailedTests = @()
    )

    if (-not $FailedTests) {
        return
    }

    # Pester's own marker, so one log search lands on both the failure and its recap entry.
    $failureMarker = '[-]'
    $testIndent = '  '
    $detailIndent = '      '
    $lineBreak = '\r?\n'

    Write-Host ''
    Write-Host 'Failed tests:' -ForegroundColor Red

    foreach ($test in $FailedTests) {

        $location = "$($test.ScriptBlock.File):$($test.ScriptBlock.StartPosition.StartLine)"

        Write-Host `
            "$testIndent$failureMarker $($test.ExpandedPath)" `
            -ForegroundColor Red
        Write-Host `
            "$detailIndent$location" `
            -ForegroundColor Red

        foreach ($errorRecord in $test.ErrorRecord) {
            foreach ($messageLine in ($errorRecord.
                    Exception.
                    Message `
                    -split $lineBreak)) {

                Write-Host `
                    "$detailIndent$messageLine" `
                    -ForegroundColor Red
            }
        }
    }
}
