<#
.NOTES
    Module-internal.
    Dot-sourced by the psm1 before Public\ModuleInstallation\,
    and by the run-integration-tests action, which installs a tested module's RequiredModules through it.
#>

# ---------------------------------------------------------------------------
# Invoke-ModuleInstallAttempt
#
#   One Install-Module call, for a retry loop to repeat.
#
#   A gallery source failure arrives as a warning,
#   followed by the same "No match was found" error a misspelt name gives.
#
#   The warning goes into the error text,
#   so a retry strategy can tell the two apart.
#
#   The original error stays inside as the inner exception.
# ---------------------------------------------------------------------------

function Invoke-ModuleInstallAttempt {
    [CmdletBinding()]
    param(
        # Install-Module's parameters, as a splat.
        [Parameter(Mandatory)]
        [hashtable] $InstallParameters
    )

    $installWarnings = $null

    try {
        # Install-Module reports a gallery failure as a non-terminating error,
        # which a retry loop would never see.
        Install-Module @InstallParameters `
            -ErrorAction Stop `
            -WarningVariable installWarnings
    }
    catch {
        $sourceWarning = $null

        if ($installWarnings) {

            $sourceWarning = $installWarnings |
                Where-Object {
                    Test-PSGallerySourceResolutionMessage `
                        -Message $_.Message
                } |
                Select-Object -First 1
        }

        if ($sourceWarning) {

            throw [System.Exception]::new(
                ("$($_.Exception.Message) " `
                    + "(caused by: $($sourceWarning.Message))"),
                $_.Exception)
        }

        throw
    }
}
