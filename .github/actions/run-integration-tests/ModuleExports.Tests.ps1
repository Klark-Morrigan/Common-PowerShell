# Shared module exports integration test, injected by Run-IntegrationTests.ps1
# for every repo in the Infrastructure-* family.
#
# The module root is passed via the MODULE_TESTS_ROOT environment variable;
# any RequiredModules declared in the manifest are installed from PSGallery,
# at the versions it declares, before the import is attempted.
#
BeforeAll {

    $root = $env:MODULE_TESTS_ROOT
    if (-not $root) {
        throw 'MODULE_TESTS_ROOT env var is not set. This file must be run via Run-IntegrationTests.ps1.'
    }

    . ([IO.Path]::Combine($PSScriptRoot, 'lib', 'Get-ContainerRunContract.ps1'))
    . ([IO.Path]::Combine($PSScriptRoot, 'lib', 'Install-ManifestRequiredModule.ps1'))

    # The install's retry loop and its single attempt, from this action's own module sources.
    #
    # Dot-sourced rather than imported: the tested module may require a released Common.PowerShell,
    # and two loaded copies would make its commands resolve by load order.
    #
    $commonPowerShellRoot = (Get-ContainerRunContract).CommonPowerShellPath

    $installFunctionFiles = @(
        'Private/ModuleInstallation/Invoke-ModuleInstallAttempt.ps1'
        'Private/Retry/Assert-RetryStrategyShape.ps1'
        'Public/Retry/BackoffStrategies/New-ExponentialBackoffStrategy.ps1'
        'Public/Retry/Invoke-WithRetry.ps1'
        'Public/Retry/TransientErrorStrategies/New-TransientNetworkRetryStrategy.ps1'
        'Public/Retry/TransientErrorStrategies/New-TransientPowerShellModuleInstallRetryStrategy.ps1'
    )

    foreach ($installFunctionFile in $installFunctionFiles) {
        . ([IO.Path]::Combine($commonPowerShellRoot, $installFunctionFile))
    }

    $psd1Path = `
        Get-ChildItem `
            -Path $root `
            -Filter '*.psd1' |
        Select-Object `
            -First 1 `
            -ExpandProperty FullName

    $Script:Manifest = Import-PowerShellDataFile $psd1Path
    $Script:ModuleName = [IO.Path]::GetFileNameWithoutExtension($psd1Path)

    # So Import-Module does not fail on a missing dependency
    # (e.g. Common.PowerShell for Infrastructure.Secrets).
    #
    # A missing key reads as $null, and @($null) would be a one-element array.
    #
    if ($Script:Manifest.RequiredModules) {

        foreach ($requirement in @($Script:Manifest.RequiredModules)) {
            Install-ManifestRequiredModule -Requirement $requirement
        }
    }

    Import-Module `
        $psd1Path `
        -Force `
        -ErrorAction Stop
}

Describe 'Module exports' -Tag 'Integration' {

    It 'all FunctionsToExport are callable after Import-Module' {

        $notFound = $Script:Manifest.FunctionsToExport |
            Where-Object {

                -not (Get-Command `
                    $_ `
                    -Module $Script:ModuleName `
                    -ErrorAction SilentlyContinue)
            }

        $notFound | Should -BeNullOrEmpty
    }
}
