# Lists everything that failed in a Pester run, at the end of the run.
#
#   Pester prints a failure where it happens, between thousands of passing lines,
#   and closes on counts alone.
#
#   The end of the log is where a reader looks first,
#   so the kind, name, place and error of each failure go there.
#
#   Failures takes the list Get-PesterFailures returns.
#
function Write-PesterFailureRecap {

    param(
        [object[]] $Failures = @()
    )

    if ($Failures.Count -eq 0) {
        return
    }

    # Pester's own marker, so one log search lands on both the failure and its recap entry.
    $failureMarker = '[-]'
    $entryIndent = '  '
    $detailIndent = '      '

    # A long message, such as two large texts compared, would push the other failures out of sight.
    #
    # The whole of it is where the failure happened.
    #
    $maximumMessageLines = 10

    Write-Host ''

    Write-Host `
        "Failures ($($Failures.Count)):" `
        -ForegroundColor Red

    foreach ($failure in $Failures) {

        Write-Host `
            "$entryIndent$failureMarker $($failure.Kind): $($failure.Name)" `
            -ForegroundColor Red

        if ($failure.File) {

            $place = $failure.Line -gt 0 `
                ? "$($failure.File):$($failure.Line)" `
                : $failure.File

            Write-Host `
                "$detailIndent$place" `
                -ForegroundColor Red
        }

        $messages = @($failure.Messages)

        foreach ($messageLine in ($messages |
                Select-Object -First $maximumMessageLines)) {

            Write-Host `
                "$detailIndent$messageLine" `
                -ForegroundColor Red
        }

        $omittedLineCount = $messages.Count - $maximumMessageLines
        if ($omittedLineCount -gt 0) {

            Write-Host `
                "$detailIndent... $omittedLineCount more line(s), shown where the failure happened" `
                -ForegroundColor Red
        }
    }
}
