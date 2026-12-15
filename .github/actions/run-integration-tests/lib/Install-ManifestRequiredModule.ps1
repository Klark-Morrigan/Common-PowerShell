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

    # Every key is read through the indexer: a manifest leaves out the keys it does not use,
    # and under strict mode reading an absent key as a property throws.
    $name = $isBareName `
        ? $Requirement `
        : $Requirement['ModuleName']

    $requiredVersion = $isBareName `
        ? $null `
        : $Requirement['RequiredVersion']

    $minimumVersion = $isBareName `
        ? $null `
        : $Requirement['ModuleVersion']

    $maximumVersion = $isBareName `
        ? $null `
        : $Requirement['MaximumVersion']

    # The same constraints, as the Install-Module parameters that carry them.
    $versionArguments = @{}

    if ($requiredVersion) {
        $versionArguments['RequiredVersion'] = $requiredVersion
    }
    if ($minimumVersion) {
        $versionArguments['MinimumVersion'] = $minimumVersion
    }
    if ($maximumVersion) {
        $versionArguments['MaximumVersion'] = $maximumVersion
    }

    $satisfyingCopy = Get-Module `
            -ListAvailable `
            -Name $name |
        Where-Object {
            (-not $requiredVersion `
                    -or $_.Version -eq [version] $requiredVersion) `
                -and (-not $minimumVersion `
                    -or $_.Version -ge [version] $minimumVersion) `
                -and (-not $maximumVersion `
                    -or $_.Version -le [version] $maximumVersion)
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
