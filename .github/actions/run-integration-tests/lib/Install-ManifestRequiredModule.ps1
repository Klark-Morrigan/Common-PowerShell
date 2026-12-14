# Installs one module a manifest's RequiredModules names, at the version the
# manifest asks for, unless an installed copy already satisfies it.
#
#   Requirement is one RequiredModules entry: a bare module name, or a
#   hashtable with ModuleName and any of ModuleVersion (a minimum),
#   RequiredVersion and MaximumVersion.
#
#   The version the manifest asks for is the one installed, so the test runs
#   against what the module declares, and a new release elsewhere changes
#   nothing until the manifest does.
#
#   A gallery that does not answer is the usual reason an install fails,
#   so a failed install is tried again, waiting longer each time.
#
function Install-ManifestRequiredModule {

    param(
        [object] $Requirement
    )

    $maximumAttempts = 3
    $firstDelaySeconds = 5

    $isBareName = $Requirement -is [string]
    $name = $isBareName `
        ? $Requirement `
        : $Requirement.ModuleName

    # Install-Module parameter names, keyed by the manifest key that carries each version.
    $versionArguments = @{}

    if (-not $isBareName) {

        if ($Requirement.RequiredVersion) {
            $versionArguments.RequiredVersion = $Requirement.RequiredVersion
        }
        if ($Requirement.ModuleVersion) {
            $versionArguments.MinimumVersion = $Requirement.ModuleVersion
        }
        if ($Requirement.MaximumVersion) {
            $versionArguments.MaximumVersion = $Requirement.MaximumVersion
        }
    }

    $satisfyingCopy = Get-Module `
            -ListAvailable `
            -Name $name |
        Where-Object {
            (-not $versionArguments.RequiredVersion `
                    -or $_.Version -eq [version] $versionArguments.RequiredVersion) `
                -and (-not $versionArguments.MinimumVersion `
                    -or $_.Version -ge [version] $versionArguments.MinimumVersion) `
                -and (-not $versionArguments.MaximumVersion `
                    -or $_.Version -le [version] $versionArguments.MaximumVersion)
        } |
        Select-Object -First 1

    if ($satisfyingCopy) {
        return
    }

    $versionText = ($versionArguments.
        Keys |
        Sort-Object |
        ForEach-Object { "$_ $($versionArguments[$_])" }) `
        -join ', '

    Write-Host "Installing $name $versionText from PSGallery ..."

    $delaySeconds = $firstDelaySeconds

    for ($attempt = 1;
            $attempt -le $maximumAttempts;
            $attempt++) {

        try {
            # SkipPublisherCheck: a module re-signed by another publisher would
            # otherwise refuse to install beside an older copy.
            Install-Module `
                -Name $name `
                @versionArguments `
                -Scope CurrentUser `
                -Force `
                -SkipPublisherCheck `
                -ErrorAction Stop

            return
        }
        catch {

            if ($attempt -eq $maximumAttempts) {
                throw "Installing $name failed after $maximumAttempts tries: $($_.Exception.Message)"
            }

            Write-Warning (
                "Installing $name failed (try $attempt of $maximumAttempts): " +
                "$($_.Exception.Message). Trying again in $delaySeconds s.")

            Start-Sleep -Seconds $delaySeconds
            $delaySeconds *= 2
        }
    }
}
