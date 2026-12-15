<#
.SYNOPSIS
    Reports a PowerShell module's version status:
    its manifest, changelog and PSGallery versions, and whether they are ready to release.

.DESCRIPTION
    Runs the release workflow's version gates locally,
    so a release can be prepared without pushing to find out:
      - the manifest ModuleVersion must equal the newest changelog version
        (the assert-changelog-version action's rule);
      - that version must not be on PSGallery yet
        (the check-version-is-new action's rule).

    The report and the gates share the functions that do the checking,
    so they cannot disagree.

    Before a version bump the report shows the version last released;
    after the bump it shows whether the bump is complete.

    Read-only: it writes nothing and only queries PSGallery.

.PARAMETER RepoPath
    Root of the module repo.

    The module is the first direct subdirectory holding a .psd1 of the same name,
    as the CI actions find it.

    Defaults to the repo this script is in, as Publish.ps1 does,
    so a bare call reports on that repo from any folder, the .menu's row among them.

.EXAMPLE
    .\Get-ModuleVersionStatus.ps1 -RepoPath C:\a_Code\Infrastructure-Network-Windows

.NOTES
    The executable body is guarded by an InvocationName check,
    so tests can dot-source the file for its function without running the report.
#>

param(
    # This script lives in scripts\, one level under the repo root.
    [string] $RepoPath = (Split-Path -Parent $PSScriptRoot)
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$actionsRoot = [IO.Path]::Combine($PSScriptRoot, '..', '.github', 'actions')
. ([IO.Path]::Combine($actionsRoot, 'lib', 'Find-ModuleDirectory.ps1'))
. ([IO.Path]::Combine($actionsRoot, 'lib', 'Get-LatestChangelogVersion.ps1'))
. ([IO.Path]::Combine($actionsRoot, 'lib', 'Test-ModuleVersionPublished.ps1'))

# The release workflow passes no changelog path, so the gate reads this default.
$script:ChangelogFileName = 'CHANGELOG.md'

function Get-ModuleVersionStatus {
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $RepoPath
    )

    $moduleDirectory = Find-ModuleDirectory -RootPath $RepoPath
    if (-not $moduleDirectory) {
        throw "Get-ModuleVersionStatus: no module directory with a .psd1 of the same name under '$RepoPath'."
    }

    $psd1 = [IO.Path]::Combine(
        $moduleDirectory.FullName,
        "$($moduleDirectory.Name).psd1")

    # Indexing, not dot access, so a manifest missing a key reads as empty under StrictMode.
    $manifest = Import-PowerShellDataFile -Path $psd1
    $manifestVersion = "$($manifest['ModuleVersion'])"

    $changelogVersion = Get-LatestChangelogVersion `
        -Changelog ([IO.Path]::Combine(
            $RepoPath,
            $script:ChangelogFileName))

    # The gallery knows a module by its manifest's base name,
    # which is the module directory's name.
    $isVersionNew = -not (Test-ModuleVersionPublished `
        -Name $moduleDirectory.Name `
        -Version $manifestVersion)

    $isChangelogInStep = $manifestVersion -eq $changelogVersion

    [PSCustomObject] @{
        Module = $moduleDirectory.Name
        ManifestVersion = $manifestVersion
        ChangelogVersion = $changelogVersion
        VersionsMatch = $isChangelogInStep
        VersionIsNew = $isVersionNew
        ExportCount = @($manifest['FunctionsToExport']).Count
        ReadyToRelease = $isChangelogInStep -and $isVersionNew
    }
}

if ($MyInvocation.InvocationName -ne '.') {

    Get-ModuleVersionStatus `
        -RepoPath $RepoPath |
        Format-List
}
