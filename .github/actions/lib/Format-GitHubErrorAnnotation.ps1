# Formats one GitHub Actions error annotation:
# the line that, written to a job's log, shows an error on the run's summary
# and, when it names a file and line, on that line of the pull request's diff.
#
#   A line break would end the command early,
#   a percent sign would be read as an escape,
#   and a colon or comma would end a property early,
#   so each is escaped the way GitHub's own toolkit does it.
#
function Format-GitHubErrorAnnotation {

    [OutputType([string])]
    param(
        [string] $Message,
        [string] $File = '',
        [int] $Line = 0,
        [string] $Title = ''
    )

    # The percent sign goes first:
    # the other escapes write percent signs of their own.
    $messageEscapes = [ordered]@{
        '%' = '%25'
        "`r" = '%0D'
        "`n" = '%0A'
    }

    $propertyOnlyEscapes = [ordered]@{
        ':' = '%3A'
        ',' = '%2C'
    }

    $escapeText = {
        param(
            [string] $Text,
            [System.Collections.IDictionary[]] $EscapeTables
        )

        foreach ($escapeTable in $EscapeTables) {
            foreach ($character in $escapeTable.Keys) {

                $Text = $Text.Replace(
                    $character,
                    $escapeTable[$character])
            }
        }

        $Text
    }

    $namedProperties = [ordered]@{}

    if ($File) {
        $namedProperties['file'] = $File
    }

    if ($Line -gt 0) {
        $namedProperties['line'] = "$Line"
    }

    if ($Title) {
        $namedProperties['title'] = $Title
    }

    $properties = foreach ($name in $namedProperties.Keys) {
        "$name=$(& $escapeText $namedProperties[$name] $messageEscapes, $propertyOnlyEscapes)"
    }

    $command = $properties `
        ? "error $($properties -join ',')" `
        : 'error'

    return "::$command::$(& $escapeText $Message $messageEscapes)"
}
