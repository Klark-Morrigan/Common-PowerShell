BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Install-ManifestRequiredModule.ps1"

    # What the action dot-sources beside it, from its own module sources.
    . "$PSScriptRoot\..\..\..\..\Common.PowerShell\Private\ModuleInstallation\Invoke-ModuleInstallAttempt.ps1"
    . "$PSScriptRoot\..\..\..\..\Common.PowerShell\Public\Retry\BackoffStrategies\New-ExponentialBackoffStrategy.ps1"
    . "$PSScriptRoot\..\..\..\..\Common.PowerShell\Public\Retry\Invoke-WithRetry.ps1"
    . "$PSScriptRoot\..\..\..\..\Common.PowerShell\Public\Retry\TransientErrorStrategies\New-TransientNetworkRetryStrategy.ps1"
    . "$PSScriptRoot\..\..\..\..\Common.PowerShell\Public\Retry\TransientErrorStrategies\New-TransientPowerShellModuleInstallRetryStrategy.ps1"

    # Builds the slice of an installed module's info the version check reads.
    function New-InstalledModuleStub {
        param(
            [string] $Version
        )

        [PSCustomObject] @{
            Version = [version] $Version }
    }
}

Describe 'Install-ManifestRequiredModule' {

    BeforeEach {

        Mock Get-Module {}
        Mock Invoke-ModuleInstallAttempt {}
        Mock Write-Host {}

        # One attempt: the retry loop has its own suite.
        Mock Invoke-WithRetry { & $ScriptBlock }
    }

    It 'installs a bare-named module, for the current user, when no copy is installed' {

        # ARRANGE

        # ACT
        Install-ManifestRequiredModule -Requirement 'Some.Module'

        # ASSERT
        Should -Invoke Invoke-ModuleInstallAttempt `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $InstallParameters['Name'] -eq 'Some.Module' `
                -and $InstallParameters['Scope'] -eq 'CurrentUser' `
                -and -not $InstallParameters.ContainsKey('RequiredVersion') `
                -and -not $InstallParameters.ContainsKey('MinimumVersion') `
                -and -not $InstallParameters.ContainsKey('MaximumVersion')
            }
    }

    It 'installs nothing for a bare name when any copy is installed' {

        # ARRANGE
        Mock Get-Module {
            New-InstalledModuleStub -Version '0.1' }

        # ACT
        Install-ManifestRequiredModule -Requirement 'Some.Module'

        # ASSERT
        Should -Invoke Invoke-ModuleInstallAttempt `
            -Times 0 `
            -Exactly
    }

    It 'looks among every installed copy, not only the loaded one' {

        # ARRANGE

        # ACT
        Install-ManifestRequiredModule -Requirement 'Some.Module'

        # ASSERT
        Should -Invoke Get-Module `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $ListAvailable `
                -and $Name -eq 'Some.Module'
            }
    }

    It 'installs at least the minimum version when only an older copy is installed' {

        # ARRANGE
        Mock Get-Module {
            New-InstalledModuleStub -Version '1.5' }

        $requirement = @{
            ModuleName = 'Some.Module'
            ModuleVersion = '2.0' }

        # ACT
        Install-ManifestRequiredModule -Requirement $requirement

        # ASSERT
        Should -Invoke Invoke-ModuleInstallAttempt `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $InstallParameters['Name'] -eq 'Some.Module' `
                -and $InstallParameters['MinimumVersion'] -eq '2.0'
            }
    }

    It 'installs nothing when a copy newer than the minimum version is installed' {

        # ARRANGE
        Mock Get-Module {
            New-InstalledModuleStub -Version '2.1' }

        $requirement = @{
            ModuleName = 'Some.Module'
            ModuleVersion = '2.0' }

        # ACT
        Install-ManifestRequiredModule -Requirement $requirement

        # ASSERT
        Should -Invoke Invoke-ModuleInstallAttempt `
            -Times 0 `
            -Exactly
    }

    It 'installs exactly the required version when only another copy is installed' {

        # ARRANGE
        Mock Get-Module {
            New-InstalledModuleStub -Version '1.2.4' }

        $requirement = @{
            ModuleName = 'Some.Module'
            RequiredVersion = '1.2.3' }

        # ACT
        Install-ManifestRequiredModule -Requirement $requirement

        # ASSERT
        Should -Invoke Invoke-ModuleInstallAttempt `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $InstallParameters['RequiredVersion'] -eq '1.2.3'
            }
    }

    It 'installs at most the maximum version when only a newer copy is installed' {

        # ARRANGE
        Mock Get-Module {
            New-InstalledModuleStub -Version '3.1' }

        $requirement = @{
            ModuleName = 'Some.Module'
            MaximumVersion = '3.0' }

        # ACT
        Install-ManifestRequiredModule -Requirement $requirement

        # ASSERT
        Should -Invoke Invoke-ModuleInstallAttempt `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $InstallParameters['MaximumVersion'] -eq '3.0'
            }
    }

    It 'gives the install three attempts' {

        # ARRANGE

        # ACT
        Install-ManifestRequiredModule -Requirement 'Some.Module'

        # ASSERT
        Should -Invoke Invoke-WithRetry `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $MaxAttempts -eq 3
            }
    }

    # Retrying only these lets a misspelt name fail at once.
    It 'retries gallery source failures and network failures' {

        # ARRANGE
        $expectedStrategyNames = @(
            'TransientPowerShellModuleInstall',
            'TransientNetwork'
        )

        # ACT
        Install-ManifestRequiredModule -Requirement 'Some.Module'

        # ASSERT
        Should -Invoke Invoke-WithRetry `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                -not (Compare-Object $RetryStrategy.Name $expectedStrategyNames)
            }
    }

    It 'waits 5 s before the first retry, then 10 s' {

        # ARRANGE
        $expectedDelays = @(5, 10)

        # ACT
        Install-ManifestRequiredModule -Requirement 'Some.Module'

        # ASSERT
        Should -Invoke Invoke-WithRetry `
            -Times 1 `
            -Exactly `
            -ParameterFilter {

                $actualDelays = 1..2 |
                    ForEach-Object { & $BackoffStrategy.GetDelay $_ $null }

                -not (Compare-Object `
                    $actualDelays `
                    $expectedDelays `
                    -SyncWindow 0)
            }
    }

    It 'throws, naming the module and the reason, when the install fails' {

        # ARRANGE
        Mock Invoke-ModuleInstallAttempt {
            throw 'Unable to resolve package source' }

        $expectedMessage = 'Installing Some.Module failed: Unable to resolve package source'

        # ACT
        $actualError = { Install-ManifestRequiredModule `
            -Requirement 'Some.Module' } |
            Should -Throw -PassThru

        # ASSERT
        $actualError.
            Exception.
            Message |
            Should -Be $expectedMessage
    }
}
