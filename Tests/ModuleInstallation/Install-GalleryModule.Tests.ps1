BeforeAll {

    . "$PSScriptRoot\..\..\Common.PowerShell\Public\Retry\BackoffStrategies\New-ExponentialBackoffStrategy.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Public\Retry\Invoke-WithRetry.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Public\Retry\TransientErrorStrategies\New-TransientNetworkRetryStrategy.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Public\Retry\TransientErrorStrategies\New-TransientPowerShellModuleInstallRetryStrategy.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Private\ModuleInstallation\Install-GalleryModule.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Private\ModuleInstallation\Invoke-ModuleInstallAttempt.ps1"
}

Describe 'Install-GalleryModule' {

    BeforeEach {

        Mock Invoke-ModuleInstallAttempt {}

        # One attempt: the retry loop has its own suite,
        # and Install-GalleryModule.IntegrationTests runs the two together.
        Mock Invoke-WithRetry { & $ScriptBlock }
    }

    It 'installs the named module for the current user, replacing what is there' {

        # ARRANGE

        # ACT
        Install-GalleryModule -Name 'Foo'

        # ASSERT
        Should -Invoke Invoke-ModuleInstallAttempt `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $InstallParameters['Name'] -eq 'Foo' -and `
                $InstallParameters['Scope'] -eq 'CurrentUser' -and `
                $InstallParameters['Force'] -and `
                $InstallParameters['AllowClobber']
            }
    }

    It 'forwards the minimum version' {

        # ARRANGE
        $expectedVersion = [Version]'1.0.0'

        # ACT
        Install-GalleryModule `
            -Name 'Foo' `
            -MinimumVersion '1.0.0'

        # ASSERT
        Should -Invoke Invoke-ModuleInstallAttempt `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $InstallParameters['MinimumVersion'] -eq $expectedVersion
            }
    }

    It 'passes no minimum version when none is given' {

        # ARRANGE

        # ACT
        Install-GalleryModule -Name 'Foo'

        # ASSERT
        Should -Invoke Invoke-ModuleInstallAttempt `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                -not $InstallParameters.ContainsKey('MinimumVersion')
            }
    }

    It 'gives the install six attempts' {

        # ARRANGE

        # ACT
        Install-GalleryModule -Name 'Foo'

        # ASSERT
        Should -Invoke Invoke-WithRetry `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $MaxAttempts -eq 6
            }
    }

    It 'retries gallery source failures and network failures' {

        # ARRANGE
        $expectedStrategyNames = @(
            'TransientPowerShellModuleInstall',
            'TransientNetwork'
        )

        # ACT
        Install-GalleryModule -Name 'Foo'

        # ASSERT
        Should -Invoke Invoke-WithRetry `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                -not (Compare-Object $RetryStrategy.Name $expectedStrategyNames)
            }
    }

    It 'waits 10 s before the first retry, doubling up to 300 s' {

        # ARRANGE
        $expectedDelays = @(10, 20, 40, 80, 160, 300)

        # ACT
        Install-GalleryModule -Name 'Foo'

        # ASSERT
        Should -Invoke Invoke-WithRetry `
            -Times 1 `
            -Exactly `
            -ParameterFilter {

                $actualDelays = 1..6 |
                    ForEach-Object { & $BackoffStrategy.GetDelay $_ $null }

                -not (Compare-Object `
                    $actualDelays `
                    $expectedDelays `
                    -SyncWindow 0)
            }
    }
}
