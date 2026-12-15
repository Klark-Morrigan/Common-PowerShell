# Returns all *.Tests.ps1 files under TestsDir, excluding the
# Integration.DockerHost and Integration.DockerTarget subdirectories
# (those require Docker and are run by separate workflows).
#
#   A file is excluded by the first folder of its path under TestsDir,
#   split on either separator, so the check holds on Windows and Linux alike.
#
function Get-UnitTestFiles {

    param(
        [string] $TestsDir
    )

    $dockerSuiteFolders = 'Integration.DockerHost', 'Integration.DockerTarget'
    $anySeparator = [char[]] '\/'

    Get-ChildItem `
        -LiteralPath $TestsDir `
        -Filter '*.Tests.ps1' `
        -Recurse `
        -File `
        -ErrorAction SilentlyContinue |
        Where-Object {

            $topFolder = [IO.Path]::GetRelativePath($TestsDir, $_.FullName).
                Split($anySeparator)[0]

            $topFolder -notin $dockerSuiteFolders
        }
}
