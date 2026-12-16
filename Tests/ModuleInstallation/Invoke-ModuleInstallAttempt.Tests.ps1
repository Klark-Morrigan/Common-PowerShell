BeforeAll {

    # Test-PSGallerySourceResolutionMessage, a pure pattern match, lives in the strategy's file.
    . "$PSScriptRoot\..\..\Common.PowerShell\Public\Retry\TransientErrorStrategies\New-TransientPowerShellModuleInstallRetryStrategy.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Private\ModuleInstallation\Invoke-ModuleInstallAttempt.ps1"

    $script:SourceWarningMessage =
        'Unable to resolve package source ' +
        'https://www.powershellgallery.com/api/v2'

    $script:NoMatchErrorMessage =
        "No match was found for the specified search criteria and " +
        "module name 'Foo'."
}

Describe 'Invoke-ModuleInstallAttempt' {

    BeforeEach {

        Mock Install-Module {}

        # A canned install writes the warning this function classifies;
        # the preference hides it from the suite's output without stopping its capture.
        $WarningPreference = 'SilentlyContinue'
    }

    It 'passes the install parameters to Install-Module' {

        # ARRANGE
        $installParameters = @{
            Name = 'Foo'
            Scope = 'CurrentUser' }

        # ACT
        Invoke-ModuleInstallAttempt -InstallParameters $installParameters

        # ASSERT
        Should -Invoke Install-Module `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Name -eq 'Foo' `
                -and $Scope -eq 'CurrentUser'
            }
    }

    # Without -ErrorAction Stop, a failed install would be non-terminating,
    # and the retry loop would never see it.
    It 'makes an install failure terminating' {

        # ARRANGE

        # ACT
        Invoke-ModuleInstallAttempt -InstallParameters @{ Name = 'Foo' }

        # ASSERT
        Should -Invoke Install-Module `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $ErrorAction -eq 'Stop'
            }
    }

    # The warning is what tells a gallery outage from a misspelt name,
    # since both end in the same "No match was found" error.
    It 'adds a gallery source warning to the error it rethrows' {

        # ARRANGE
        $warning = $script:SourceWarningMessage
        $errorMessage = $script:NoMatchErrorMessage

        Mock Install-Module {

            Write-Warning $warning
            throw $errorMessage
        }

        $expectedMessage = "$errorMessage (caused by: $warning)"

        # ACT
        $actualError = { Invoke-ModuleInstallAttempt `
            -InstallParameters @{ Name = 'Foo' } } |
            Should -Throw -PassThru

        # ASSERT
        $actualError.
            Exception.
            Message |
            Should -Be $expectedMessage
    }

    It 'keeps the original error inside the one it rethrows' {

        # ARRANGE
        $warning = $script:SourceWarningMessage
        $errorMessage = $script:NoMatchErrorMessage

        Mock Install-Module {

            Write-Warning $warning
            throw $errorMessage
        }

        # ACT
        $actualError = { Invoke-ModuleInstallAttempt `
            -InstallParameters @{ Name = 'Foo' } } |
            Should -Throw -PassThru

        # ASSERT
        $actualError.
            Exception.
            InnerException.
            Message |
            Should -Be $errorMessage
    }

    It 'rethrows the error unchanged when no warning names the gallery source' {

        # ARRANGE
        $errorMessage = $script:NoMatchErrorMessage

        Mock Install-Module {

            Write-Warning 'Some other warning'
            throw $errorMessage
        }

        # ACT
        $actualError = { Invoke-ModuleInstallAttempt `
            -InstallParameters @{ Name = 'Foo' } } |
            Should -Throw -PassThru

        # ASSERT
        $actualError.
            Exception.
            Message |
            Should -Be $errorMessage
    }

    It 'rethrows the error unchanged when the install writes no warning' {

        # ARRANGE
        $errorMessage = $script:NoMatchErrorMessage

        Mock Install-Module {
            throw $errorMessage }

        # ACT
        $actualError = { Invoke-ModuleInstallAttempt `
            -InstallParameters @{ Name = 'Foo' } } |
            Should -Throw -PassThru

        # ASSERT
        $actualError.
            Exception.
            Message |
            Should -Be $errorMessage
    }
}
