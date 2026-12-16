<#
.NOTES
    Module-internal.
    Dot-sourced by the psm1 before Public\ModuleInstallation\.
#>

# ---------------------------------------------------------------------------
# Install-GalleryModule
#
#   Installs a module from PSGallery for the current user,
#   riding out the gallery's transient failures.
#
#   Six attempts, 10 s apart and doubling (capped at 300 s),
#   wait about 5 min in all:
#   long enough to clear a source-resolution blip,
#   short enough that a real outage fails the run.
#
#   A permanent failure, such as a misspelt name, fails on the first attempt.
# ---------------------------------------------------------------------------

function Install-GalleryModule {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [Version] $MinimumVersion
    )

    $maxAttempts = 6
    $initialDelaySeconds = 10
    $maxDelaySeconds = 300

    $installParams = @{

        Name = $Name
        Scope = 'CurrentUser'
        Force = $true

        # A command this module exports may already come from another module,
        # such as one this module was split out of.
        #
        # Without it, Install-Module refuses the install.
        #
        AllowClobber = $true
    }

    if ($MinimumVersion) {
        $installParams.MinimumVersion = $MinimumVersion
    }

    # PowerShellGet wraps network failures in generic exceptions,
    # so the network strategy's message patterns are what catch them.
    Invoke-WithRetry `
        -OperationName "Install-Module $Name" `
        -RetryStrategy @(
            (New-TransientPowerShellModuleInstallRetryStrategy),
            (New-TransientNetworkRetryStrategy)
        ) `
        -BackoffStrategy (New-ExponentialBackoffStrategy `
            -InitialDelaySeconds $initialDelaySeconds `
            -MaxIntervalSeconds $maxDelaySeconds) `
        -MaxAttempts $maxAttempts `
        -ScriptBlock {
            Invoke-ModuleInstallAttempt -InstallParameters $installParams }
}
