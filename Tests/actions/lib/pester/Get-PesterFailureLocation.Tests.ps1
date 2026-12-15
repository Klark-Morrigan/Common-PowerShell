BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Get-PesterFailureLocation.ps1"

    # Builds an error the way a failed Should does:
    # the place is in the error's target.
    function New-AssertionErrorRecord {
        param(
            [string] $File,
            [int] $Line
        )

        $target = [System.Collections.Generic.Dictionary[string, object]]::new()

        $target['Message'] = 'Expected 1, but got 2.'
        $target['File'] = $File
        $target['Line'] = $Line

        [System.Management.Automation.ErrorRecord]::new(
            [Exception]::new('Expected 1, but got 2.'),
            'PesterAssertionFailed',
            [System.Management.Automation.ErrorCategory]::InvalidResult,
            $target)
    }

    # Builds an error with no place at all:
    # a bare target and no invocation.
    function New-PlacelessErrorRecord {

        [System.Management.Automation.ErrorRecord]::new(
            [Exception]::new('no place'),
            'Placeless',
            [System.Management.Automation.ErrorCategory]::NotSpecified,
            $null)
    }
}

Describe 'Get-PesterFailureLocation' {

    Context 'an assertion failed' {

        It 'returns the file and line of the assertion' {

            $errorRecord = New-AssertionErrorRecord `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -Line 42

            $location = Get-PesterFailureLocation `
                -ErrorRecord $errorRecord `
                -FallbackFile 'D:\repo\Tests\Suite.Tests.ps1' `
                -FallbackLine 7

            $location.File | Should -Be 'D:\repo\Tests\Suite.Tests.ps1'
            $location.Line | Should -Be 42
        }
    }

    Context 'something threw' {

        It 'returns the file and line it was thrown at' {

            try {
                throw 'boom'
            }
            catch {
                $errorRecord = $_
            }

            # The fallback is line 0, which no throw can be on.
            $location = Get-PesterFailureLocation `
                -ErrorRecord $errorRecord `
                -FallbackFile 'fallback.ps1' `
                -FallbackLine 0

            $location.File | Should -Be $PSCommandPath
            $location.Line | Should -Be $errorRecord.InvocationInfo.ScriptLineNumber
            $location.Line | Should -BeGreaterThan 0
        }
    }

    Context 'the error names no place' {

        It 'returns the fallback' {

            $location = Get-PesterFailureLocation `
                -ErrorRecord (New-PlacelessErrorRecord) `
                -FallbackFile 'D:\repo\Tests\Suite.Tests.ps1' `
                -FallbackLine 7

            $location.File | Should -Be 'D:\repo\Tests\Suite.Tests.ps1'
            $location.Line | Should -Be 7
        }
    }

    Context 'there is no error' {

        It 'returns the fallback' {

            $location = Get-PesterFailureLocation `
                -ErrorRecord @() `
                -FallbackFile 'D:\repo\Tests\Suite.Tests.ps1' `
                -FallbackLine 7

            $location.File | Should -Be 'D:\repo\Tests\Suite.Tests.ps1'
            $location.Line | Should -Be 7
        }
    }

    Context 'the first error names no place and the second does' {

        It 'returns the place of the second' {

            $errorRecords = @(
                New-PlacelessErrorRecord
                New-AssertionErrorRecord `
                    -File 'D:\repo\Tests\Other.Tests.ps1' `
                    -Line 9
            )

            $location = Get-PesterFailureLocation `
                -ErrorRecord $errorRecords `
                -FallbackFile 'fallback.ps1' `
                -FallbackLine 7

            $location.File | Should -Be 'D:\repo\Tests\Other.Tests.ps1'
            $location.Line | Should -Be 9
        }
    }
}
