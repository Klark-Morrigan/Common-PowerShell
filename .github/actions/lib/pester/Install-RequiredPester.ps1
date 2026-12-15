# Makes sure the required Pester version is installed, and returns it.
#
#   Downloads only when that version is missing,
#   so a machine that has it needs no network for a test run.
#
#   Depends on Find-RequiredPester and Get-RequiredPesterVersion being dot-sourced into the same scope.
#
function Install-RequiredPester {

    [OutputType([System.Management.Automation.PSModuleInfo])]
    param()

    $installed = Find-RequiredPester

    if ($installed) {
        return $installed
    }

    $requiredVersion = Get-RequiredPesterVersion

    Write-Host `
        "Pester $requiredVersion not found - installing ..." `
        -ForegroundColor Cyan

    # SkipPublisherCheck:
    # Windows ships an old Pester signed by another publisher,
    # and without the switch the install refuses to sit beside it.
    Install-Module `
        -Name Pester `
        -RequiredVersion $requiredVersion `
        -Scope CurrentUser `
        -Force `
        -SkipPublisherCheck

    $installed = Find-RequiredPester

    if (-not $installed) {
        throw "Pester $requiredVersion is still not installed, though its install reported no error."
    }
    return $installed
}
