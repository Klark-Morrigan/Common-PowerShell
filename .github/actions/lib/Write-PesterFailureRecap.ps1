# Lists everything that failed in a Pester run, at the end of the run.
#
#   Pester prints a failure where it happens, between thousands of passing
#   lines, and closes on counts alone.
#
#   The end of the log is where a reader looks first,
#   so the kind, name, location and error of each failure go there.
#
#   Result takes the object Invoke-Pester returns when Run.PassThru is set.
#
function Write-PesterFailureRecap {
    param(
        [object] $Result
    )

    # Pester's own marker, so one log search lands on both the failure and its recap entry.
    $failureMarker = '[-]'
    $entryIndent = '  '
    $detailIndent = '      '
    $lineBreak = '\r?\n'

    $testKind = 'test'

    # A block fails when its BeforeAll or AfterAll throws, even with every test in it passing.
    $blockKind = 'setup or teardown'

    # A test file fails when it throws or does not parse while Pester looks for its tests,
    # so none of them run.
    $containerKind = 'test file that did not load'

    $failures = @(
        foreach ($test in $Result.Failed) {

            [pscustomobject]@{
                Kind = $testKind
                Name = $test.ExpandedPath
                ScriptBlock = $test.ScriptBlock
                ErrorRecord = $test.ErrorRecord
            }
        }
        foreach ($block in $Result.FailedBlocks) {

            [pscustomobject]@{
                Kind = $blockKind
                Name = $block.ExpandedPath
                ScriptBlock = $block.ScriptBlock
                ErrorRecord = $block.ErrorRecord
            }
        }
        foreach ($container in $Result.FailedContainers) {

            # No script block: the file's path is both its name and its location.
            [pscustomobject]@{
                Kind = $containerKind
                Name = "$($container.Item)"
                ScriptBlock = $null
                ErrorRecord = $container.ErrorRecord
            }
        }
    )

    if ($failures.Count -eq 0) {
        return
    }

    Write-Host ''
    Write-Host `
        "Failures ($($failures.Count)):" `
        -ForegroundColor Red

    foreach ($failure in $failures) {

        Write-Host `
            "$entryIndent$failureMarker $($failure.Kind): $($failure.Name)" `
            -ForegroundColor Red

        if ($failure.ScriptBlock) {

            $location = "$($failure.ScriptBlock.File):$($failure.ScriptBlock.StartPosition.StartLine)"

            Write-Host `
                "$detailIndent$location" `
                -ForegroundColor Red
        }

        foreach ($errorRecord in $failure.ErrorRecord) {
            foreach ($messageLine in ($errorRecord.Exception.Message -split $lineBreak)) {

                Write-Host `
                    "$detailIndent$messageLine" `
                    -ForegroundColor Red
            }
        }
    }
}
