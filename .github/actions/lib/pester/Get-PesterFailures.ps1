# Lists everything that failed in a Pester run:
# tests, setup or teardown blocks, and test files that did not load,
# one entry each, with its kind, name, place and error messages.
#
#   Pester's FailedCount holds failed tests alone.
#
#   A test file that throws or does not parse runs no test,
#   and a throwing AfterAll fails no test,
#   so a run judged on FailedCount passes with either.
#
#   A run that found no test is not a failed one:
#   a test file that loads and holds no test adds nothing here.
#
#   Result takes the object Invoke-Pester returns when Run.PassThru is set.
#
#   RunRoot and ReportRoot, given together, say where the run saw the repo
#   and where whoever reads the list has it: every path in the list is then
#   one the reader can open.
#
#   Depends on ConvertTo-ReportPath and Get-PesterFailureLocation
#   being dot-sourced into the same scope.
#
function Get-PesterFailures {

    [OutputType([object[]])]
    param(
        [object] $Result,
        [string] $RunRoot = '',
        [string] $ReportRoot = ''
    )

    if ($null -eq $Result) {
        throw 'Pester returned no result, so nothing can be said about the run. Its own error, if any, is above.'
    }

    $testKind = 'test'

    # A block fails when its BeforeAll or AfterAll throws,
    # even with every test in it passing.
    $blockKind = 'setup or teardown'

    # A test file fails when it throws or does not parse while Pester looks for its tests,
    # so none of them run.
    $containerKind = 'test file that did not load'

    $noLine = 0
    $lineBreakPattern = '\r?\n'

    # A test and a block are named by their Describe path and start where their script block does.
    $pathNamedFailures = @(

        foreach ($test in $Result.Failed) {

            [PSCustomObject] @{
                Kind = $testKind;
                Source = $test }
        }

        foreach ($block in $Result.FailedBlocks) {

            [PSCustomObject] @{
                Kind = $blockKind;
                Source = $block }
        }
    )

    $unplacedFailures = @(
        foreach ($failure in $pathNamedFailures) {

            $scriptBlock = $failure.Source.ScriptBlock

            [PSCustomObject] @{
                Kind = $failure.Kind
                Name = $failure.Source.ExpandedPath
                NameIsPath = $false
                ErrorRecord = $failure.Source.ErrorRecord

                StartFile = $scriptBlock `
                    ? $scriptBlock.File `
                    : ''

                StartLine = $scriptBlock `
                    ? $scriptBlock.StartPosition.StartLine : `
                    $noLine
            }
        }

        foreach ($container in $Result.FailedContainers) {

            # A test file has no script block:
            # its path is both its name and its place.
            [PSCustomObject] @{
                Kind = $containerKind
                Name = "$($container.Item)"
                NameIsPath = $true
                ErrorRecord = $container.ErrorRecord
                StartFile = "$($container.Item)"
                StartLine = $noLine
            }
        }
    )

    $failures = foreach ($failure in $unplacedFailures) {

        $location = Get-PesterFailureLocation `
            -ErrorRecord $failure.ErrorRecord `
            -FallbackFile $failure.StartFile `
            -FallbackLine $failure.StartLine

        # Converted here, once, so the recap and the annotations name the same path.
        $reportFile = ConvertTo-ReportPath `
            -Path $location.File `
            -RunRoot $RunRoot `
            -ReportRoot $ReportRoot

        $reportName = $failure.NameIsPath `
            ? (ConvertTo-ReportPath `
                -Path $failure.Name `
                -RunRoot $RunRoot `
                -ReportRoot $ReportRoot) `
            : $failure.Name

        [PSCustomObject] @{
            Kind = $failure.Kind
            Name = $reportName
            File = $reportFile
            Line = $location.Line
            Messages = @(
                foreach ($errorRecord in $failure.ErrorRecord) {

                    $errorRecord.
                        Exception.
                        Message `
                        -split $lineBreakPattern
                }
            )
        }
    }

    # Always an array, through the comma-operator wrap:
    # a lone failure would otherwise come back as one object,
    # which has no .Count under strict mode.
    return , @($failures)
}
