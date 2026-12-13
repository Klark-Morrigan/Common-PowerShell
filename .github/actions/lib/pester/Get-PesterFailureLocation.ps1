# Says where a failure happened:
# the file and line its error points at.
#
#   A failed assertion keeps its place in the error's target,
#   because the error itself is raised inside Pester.
#
#   Any other error keeps it where it was thrown.
#
#   When no error names a place, the fallback stands in:
#   where the failed test or block starts.
#
function Get-PesterFailureLocation {

    param(
        [object[]] $ErrorRecord = @(),
        [string] $FallbackFile = '',
        [int] $FallbackLine = 0
    )

    $assertionFileKey = 'File'
    $assertionLineKey = 'Line'

    foreach ($record in $ErrorRecord) {

        $target = $record.TargetObject

        if ($target -is [System.Collections.IDictionary] `
                -and $target[$assertionFileKey]) {

            return [PSCustomObject] @{
                File = "$($target[$assertionFileKey])"
                Line = [int] $target[$assertionLineKey]
            }
        }

        $invocation = $record.InvocationInfo

        if ($invocation `
                -and $invocation.ScriptName) {

            return [PSCustomObject] @{
                File = $invocation.ScriptName
                Line = $invocation.ScriptLineNumber
            }
        }
    }

    return [PSCustomObject] @{
        File = $FallbackFile
        Line = $FallbackLine
    }
}
