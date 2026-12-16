<#
.NOTES
    Module-internal.
    Dot-sourced by the psm1 before Public\ModuleInstallation\.
#>

# ---------------------------------------------------------------------------
# Get-HighestInstalledModule
#
#   The highest installed version of a module on the module path,
#   or nothing when no copy is installed.
#
#   It is the copy Import-Module picks when given only a name.
# ---------------------------------------------------------------------------

function Get-HighestInstalledModule {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Name
    )

    Get-Module `
        -ListAvailable `
        -Name $Name |
        Sort-Object Version -Descending |
        Select-Object -First 1
}
