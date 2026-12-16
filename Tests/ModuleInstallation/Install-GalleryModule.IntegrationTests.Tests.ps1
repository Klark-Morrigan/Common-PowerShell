BeforeAll {

    # The install and the real retry loop, strategies and backoff together;
    # only the gallery and the clock are stood in for.
    . "$PSScriptRoot\..\..\Common.PowerShell\Private\Retry\Assert-RetryStrategyShape.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Public\Retry\BackoffStrategies\New-ExponentialBackoffStrategy.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Public\Retry\Invoke-WithRetry.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Public\Retry\TransientErrorStrategies\New-TransientNetworkRetryStrategy.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Public\Retry\TransientErrorStrategies\New-TransientPowerShellModuleInstallRetryStrategy.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Private\ModuleInstallation\Install-GalleryModule.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Private\ModuleInstallation\Invoke-ModuleInstallAttempt.ps1"

    # One spot to update when PowerShellGet's wording shifts.
    $script:SourceErrorMessage =
        'Unable to resolve package source ' +
        'https://www.powershellgallery.com/api/v2'

    $script:NoMatchErrorMessage =
        "No match was found for the specified search criteria and " +
        "module name 'Posh-SHH'. " +
        "Try Get-PSRepository to see all available registered module repositories."
}

Describe 'Install-GalleryModule' {

    BeforeEach {

        Mock Install-Module {}

        # Failure-path cases would otherwise sleep 10 s and more per retry.
        Mock Start-Sleep {}

        # The retry lines and the canned gallery errors would read like real failures in the suite's output.
        #
        # Warnings are hidden through the preference, not a mock:
        # the install's warning still has to reach the -WarningVariable that classifies it.
        #
        Mock Write-Host {}
        $WarningPreference = 'SilentlyContinue'
    }

    # Write-Error is non-terminating unless the caller bound -ErrorAction Stop.
    #
    # Without it, the catch would never see the failure,
    # and the install would fall through to whatever version is cached.
    #
    It 'retries a failure the install reports as non-terminating' {

        # ARRANGE
        $script:attempt = 0
        $message = $script:SourceErrorMessage

        Mock Install-Module {

            $script:attempt++

            if ($script:attempt -lt 2) {
                Write-Error $message
            }
        }

        # ACT
        Install-GalleryModule -Name 'Foo'

        # ASSERT
        Should -Invoke Install-Module `
            -Times 2 `
            -Exactly
    }

    It 'succeeds when an attempt after a transient failure works' {

        # ARRANGE
        $script:attempt = 0
        $message = $script:SourceErrorMessage

        Mock Install-Module {

            $script:attempt++

            if ($script:attempt -lt 3) {
                throw $message
            }
        }

        # ACT
        Install-GalleryModule -Name 'Foo'

        # ASSERT
        Should -Invoke Install-Module `
            -Times 3 `
            -Exactly
    }

    It 'rethrows a persistent transient failure after six attempts' {

        # ARRANGE
        $message = $script:SourceErrorMessage

        Mock Install-Module {
            throw $message }

        # ACT
        $actualError = { Install-GalleryModule `
            -Name 'Foo' } |
            Should -Throw -PassThru

        # ASSERT
        $actualError.
            Exception.
            Message |
            Should -BeLike '*resolve package source*'

        Should -Invoke Install-Module `
            -Times 6 `
            -Exactly
    }

    # "No match was found" alone is what a misspelt name gives,
    # so it fails at once rather than waiting out the retry budget.
    It 'does not retry a permanent failure' {

        # ARRANGE
        $message = $script:NoMatchErrorMessage

        Mock Install-Module {
            throw $message }

        # ACT
        { Install-GalleryModule `
            -Name 'Foo' } |
            Should -Throw -ExpectedMessage '*No match was found*'

        # ASSERT
        Should -Invoke Install-Module `
            -Times 1 `
            -Exactly

        Should -Invoke Start-Sleep `
            -Times 0
    }

    # The gallery reports a source failure as a warning,
    # then fails with the same "No match was found" a misspelt name gives.
    It 'retries a "No match was found" failure that a gallery source warning preceded' {

        # ARRANGE
        $script:attempt = 0
        $warning = $script:SourceErrorMessage
        $errorMessage = $script:NoMatchErrorMessage

        Mock Install-Module {

            $script:attempt++
            Write-Warning $warning

            if ($script:attempt -lt 2) {
                throw $errorMessage
            }
        }

        # ACT
        Install-GalleryModule -Name 'Foo'

        # ASSERT
        Should -Invoke Install-Module `
            -Times 2 `
            -Exactly
    }

    # PowerShellGet wraps network failures in generic exceptions;
    # only the network strategy's message patterns catch them.
    It 'retries a network failure' {

        # ARRANGE
        $script:attempt = 0

        Mock Install-Module {

            $script:attempt++

            if ($script:attempt -lt 2) {
                throw 'The operation has timed out.'
            }
        }

        # ACT
        Install-GalleryModule -Name 'Foo'

        # ASSERT
        Should -Invoke Install-Module `
            -Times 2 `
            -Exactly
    }

    # No sleep follows the last failed attempt: it would only delay the throw.
    It 'waits 10, 20, 40, 80 and 160 s between six failed attempts' {

        # ARRANGE
        $message = $script:SourceErrorMessage

        Mock Install-Module {
            throw $message }

        $expectedDelays = @(10, 20, 40, 80, 160)

        # ACT
        { Install-GalleryModule -Name 'Foo' } |
            Should -Throw

        # ASSERT
        foreach ($expectedDelay in $expectedDelays) {

            Should -Invoke Start-Sleep `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Seconds -eq $expectedDelay
                }
        }

        Should -Invoke Start-Sleep `
            -Times 5 `
            -Exactly
    }
}
