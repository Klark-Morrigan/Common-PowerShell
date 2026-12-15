# Converts a path as a test run saw it into the path whoever reads the
# report knows the same file by.
#
#   A run inside a container sees the repo where it is mounted,
#   so a failure's file is a path that exists nowhere on the host.
#
#   A report naming that path points at nothing:
#   a GitHub annotation on it attaches to no line of the pull request.
#
#   RunRoot is where the run saw the repo, ReportRoot where the reader has it.
#
#   With either one missing, or a path outside RunRoot, the path comes back unchanged.
#
function ConvertTo-ReportPath {

    [OutputType([string])]
    param(
        [string] $Path,
        [string] $RunRoot = '',
        [string] $ReportRoot = ''
    )

    if (-not $RunRoot `
            -or -not $ReportRoot) {

        return $Path
    }

    $windowsSeparator = '\'
    $unixSeparator = '/'
    $anySeparator = $windowsSeparator, $unixSeparator

    # A root keeps the separator of the system it is a path on.
    $runSeparator = $RunRoot.Contains($windowsSeparator) `
        ? $windowsSeparator `
        : $unixSeparator

    $reportSeparator = $ReportRoot.Contains($windowsSeparator) `
        ? $windowsSeparator `
        : $unixSeparator

    # The separator closes the root, so /repository is not taken for a path under /repo.
    $runRootPrefix = $RunRoot.TrimEnd($anySeparator) + $runSeparator

    if (-not $Path.StartsWith($runRootPrefix, [StringComparison]::Ordinal)) {
        return $Path
    }

    $pathUnderRoot = $Path.
        Substring($runRootPrefix.Length).
        Replace($runSeparator, $reportSeparator)

    return $ReportRoot.TrimEnd($anySeparator) `
        + $reportSeparator `
        + $pathUnderRoot
}
