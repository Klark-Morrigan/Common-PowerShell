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
#   so a transient failure is tried again, waiting longer each time.
#
#   A permanent one, such as a misspelt name, fails at once.
#
#   Depends on Common.PowerShell's Invoke-WithRetry, its strategy factories and Invoke-ModuleInstallAttempt
#   being dot-sourced into the same scope.
#
function Install-ManifestRequiredModule {

    param(
        [object] $Requirement
    )

    $maxAttempts = 3
    $initialDelaySeconds = 5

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

    $installParameters = @{
        Name = $name
        Scope = 'CurrentUser'
        Force = $true

        # A module re-signed by another publisher would otherwise refuse to install beside an older copy.
        SkipPublisherCheck = $true
    }

    $installParameters += $versionArguments

    try {
        Invoke-WithRetry `
            -OperationName "Installing $name" `
            -RetryStrategy @(
                (New-TransientPowerShellModuleInstallRetryStrategy),
                (New-TransientNetworkRetryStrategy)
            ) `
            -BackoffStrategy (New-ExponentialBackoffStrategy -InitialDelaySeconds $initialDelaySeconds) `
            -MaxAttempts $maxAttempts `
            -ScriptBlock {
                Invoke-ModuleInstallAttempt -InstallParameters $installParameters }
    }
    catch {
        throw "Installing $name failed: $($_.Exception.Message)"
    }
}
