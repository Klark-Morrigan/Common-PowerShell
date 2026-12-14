<#
.SYNOPSIS
    Reads the SSH test image's name from the default of the image-name input
    of Common-Automation's build-ssh-test-image action.

.DESCRIPTION
    CI builds the image through that action, under that default name, and the
    SSH integration tests start containers from it by the same name.

    A local run builds the image itself, so it takes the name from the same place
    rather than keeping a copy that could drift.

    Throws when the file is missing or declares no default for image-name:
    a local build under a guessed name would not be the image the tests use.
#>

function Get-SshTestImageName {

    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $ActionFile
    )

    if (-not (Test-Path -LiteralPath $ActionFile)) {
        throw "The SSH test image's action file was not found at $ActionFile."
    }

    $actionText = Get-Content `
        -LiteralPath $ActionFile `
        -Raw

    # The image-name input, then the default line inside its block: one more level of
    # indentation than the input itself, before the next line at the input's level.
    $imageNameDefaultPattern =
        '(?m)^(?<indent>[ ]*)image-name:[ ]*\r?\n' +
        '(?:\k<indent>[ ]+.*\r?\n)*?' +
        '\k<indent>[ ]+default:[ ]*''?(?<name>[^''\r\n]+?)''?[ ]*\r?$'

    $match = [regex]::Match($actionText, $imageNameDefaultPattern)

    if (-not $match.Success) {
        throw "The image-name input in $ActionFile declares no default."
    }

    return $match.
        Groups['name'].
        Value
}
