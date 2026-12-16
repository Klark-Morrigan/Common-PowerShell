<#
.NOTES
    Module-internal.
    Dot-sourced by the psm1 before Public\ModuleInstallation\.
#>

# ---------------------------------------------------------------------------
# Import-ModuleIntoGlobalScope
#
#   Loads a module into the global scope, so the script that asked for it
#   calls its commands through this import rather than through auto-loading.
#
#   Auto-loading picks the alphabetically-first module exporting a command,
#   which can be a stale copy a renamed or split module left behind.
#
#   Without -Global, a function of this module would import into this
#   module's own session state, out of the caller's sight.
#
#   Get-Module here sees this module's session state as well as the global one.
#
#   A module another module pulled in through RequiredModules shows here
#   while the caller cannot see it, so a loaded copy is imported again
#   rather than skipped.
# ---------------------------------------------------------------------------

function Import-ModuleIntoGlobalScope {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        # The version to load: the highest installed one.
        [Version] $Version
    )

    $loaded = @(Get-Module -Name $Name)

    $isOnlyLoadedCopy =
        $loaded.Count -eq 1 `
        -and $loaded[0].Version -eq $Version

    if ($isOnlyLoadedCopy) {

        # Without -Force the loaded copy is reused, not run again;
        # the import only adds it to the global module table.
        Import-Module $Name `
            -RequiredVersion $Version `
            -Global `
            -ErrorAction Stop

        return
    }

    # An older and a newer copy both loaded
    # make command resolution depend on load order.
    if ($loaded) {

        Write-Host `
            "Unloading $Name $($loaded.Version -join ', ') to load $Version" `
            -ForegroundColor DarkGray

        $loaded |
            Remove-Module -Force
    }

    Import-Module $Name `
        -Force `
        -Global `
        -ErrorAction Stop
}
