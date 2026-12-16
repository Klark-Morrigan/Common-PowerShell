function Invoke-ModuleInstall {
    <#
    .SYNOPSIS
        Installs a module from PSGallery if absent or below the required
        minimum version, then imports it.

    .DESCRIPTION
        The install step every infrastructure setup script shares.

        It installs for the current user,
        and retries the gallery's transient failures for about 5 min.

        It then loads the highest installed version into the global scope,
        so the calling script's commands resolve to this version:

          - Loaded copies of other versions are unloaded first.
          - A copy of that version already loaded is reused, not run again.

        It cannot install Common.PowerShell itself:
        each script installs that first, with a short inline guard,
        which also makes sure the NuGet package provider is present.

    .PARAMETER ModuleName
        The name of the module to install and import.

    .PARAMETER MinimumVersion
        The minimum acceptable version.

        If the installed version is below
        this, the module is reinstalled.

        When omitted, any installed version
        is accepted and only a missing module triggers an install.

    .EXAMPLE
        Invoke-ModuleInstall `
            -ModuleName 'Infrastructure.Secrets' `
            -MinimumVersion '1.1.0'

    .EXAMPLE
        Invoke-ModuleInstall `
            -ModuleName 'Posh-SSH'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $ModuleName,

        [Parameter()]
        [Version] $MinimumVersion
    )

    $installed = Get-HighestInstalledModule -Name $ModuleName

    # When MinimumVersion is omitted, install only if the module is absent.
    #
    # When provided, also reinstall if the version is too old.
    #
    $needsInstall = -not $installed `
        -or ($MinimumVersion -and $installed.Version -lt $MinimumVersion)

    if ($needsInstall) {

        $versionLabel = $MinimumVersion `
            ? " >= $MinimumVersion" `
            : ''

        # Naming the outdated copy tells an upgrade from a first install.
        $installedLabel = $installed `
            ? " (installed: $($installed.Version))" `
            : ''

        Write-Host `
            "Installing $ModuleName$versionLabel from PSGallery$installedLabel ..." `
            -ForegroundColor Cyan

        Install-GalleryModule `
            -Name $ModuleName `
            -MinimumVersion $MinimumVersion

        # Scanned again so the load picks up the copy just installed.
        $installed = Get-HighestInstalledModule -Name $ModuleName
    }

    # With nothing installed, the import still runs and reports the missing module.
    $version = $installed `
        ? $installed.Version `
        : $null

    Import-ModuleIntoGlobalScope `
        -Name $ModuleName `
        -Version $version
}
