# Returns the latest released version in a Keep a Changelog file,
# or nothing when the file has no version section yet.
# Shared by the release gate and the local release report, so both read the changelog the same way.
function Get-LatestChangelogVersion {

    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Changelog
    )

    # First heading of the shape '## [X.Y.Z...]'. The digit anchor skips
    # '## [Unreleased]'; the first match is the most recent release.
    foreach ($line in Get-Content -LiteralPath $Changelog) {
        if ($line -match '^##\s+\[(\d+\.\d+\.\d+[^\]]*)\]') {
            return $Matches[1]
        }
    }
}
