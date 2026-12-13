BeforeAll {
    . "$PSScriptRoot\..\.github\actions\run-unit-tests\lib\Write-FailedTestRecap.ps1"

    # Builds the slice of a Pester test object the recap reads.
    function New-FailedTestStub {
        param(
            [string] $ExpandedPath,
            [string] $File,
            [int] $StartLine,
            [string[]] $ErrorMessages
        )

        [pscustomobject]@{
            ExpandedPath = $ExpandedPath
            ScriptBlock  = [pscustomobject]@{
                File = $File
                StartPosition = [pscustomobject]@{
                    StartLine = $StartLine }
            }
            ErrorRecord  = @(
                foreach ($message in $ErrorMessages) {
                    [pscustomobject]@{
                        Exception = [pscustomobject]@{
                            Message = $message } }
                }
            )
        }
    }
}

Describe 'Write-FailedTestRecap' {

    BeforeEach {

        $Script:WrittenLines = [System.Collections.Generic.List[string]]::new()

        Mock Write-Host {
            $Script:WrittenLines.Add("$Object") }
    }

    Context 'no test failed' {

        It 'writes nothing' {

            Write-FailedTestRecap -FailedTests @()

            $Script:WrittenLines | Should -HaveCount 0
        }
    }

    Context 'one test failed' {

        BeforeEach {

            $failedTest = New-FailedTestStub `
                -ExpandedPath 'Remove-VmSeedIso.ISO file absent.skips Remove-Item' `
                -File 'D:\repo\Tests\Remove-VmSeedIso.Tests.ps1' `
                -StartLine 42 `
                -ErrorMessages 'Expected 0, but got 1.'

            Write-FailedTestRecap `
                -FailedTests $failedTest
        }

        It 'opens with a heading' {

            $Script:WrittenLines |
                Should -Contain 'Failed tests:'
        }

        It 'names the test by its full path, behind the failure marker' {

            $Script:WrittenLines |
                Should -Contain '  [-] Remove-VmSeedIso.ISO file absent.skips Remove-Item'
        }

        It 'gives the file and line the test starts at' {

            $Script:WrittenLines |
                Should -Contain '      D:\repo\Tests\Remove-VmSeedIso.Tests.ps1:42'
        }

        It 'gives the error message' {

            $Script:WrittenLines |
                Should -Contain '      Expected 0, but got 1.'
        }
    }

    Context 'the error message spans several lines' {

        It 'indents every line of it' {

            $failedTest = New-FailedTestStub `
                -ExpandedPath 'Suite.fails' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 7 `
                -ErrorMessages "Expected strings to be the same.`r`nExpected: 'a'`nBut was:  'b'"

            Write-FailedTestRecap -FailedTests $failedTest

            $Script:WrittenLines | Should -Contain '      Expected strings to be the same.'
            $Script:WrittenLines | Should -Contain "      Expected: 'a'"
            $Script:WrittenLines | Should -Contain "      But was:  'b'"
        }
    }

    Context 'the test carries several errors' {

        It 'gives every error message' {

            $failedTest = New-FailedTestStub `
                -ExpandedPath 'Suite.fails twice' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 7 `
                -ErrorMessages 'The test threw.', 'The teardown threw.'

            Write-FailedTestRecap -FailedTests $failedTest

            $Script:WrittenLines | Should -Contain '      The test threw.'
            $Script:WrittenLines | Should -Contain '      The teardown threw.'
        }
    }

    Context 'several tests failed' {

        It 'lists every test, in run order, under one heading' {

            $failedTests = @(
                New-FailedTestStub `
                    -ExpandedPath 'First.fails' `
                    -File 'D:\repo\Tests\First.Tests.ps1' `
                    -StartLine 3 `
                    -ErrorMessages 'first error'
                New-FailedTestStub `
                    -ExpandedPath 'Second.fails' `
                    -File 'D:\repo\Tests\Second.Tests.ps1' `
                    -StartLine 9 `
                    -ErrorMessages 'second error'
            )

            Write-FailedTestRecap -FailedTests $failedTests

            $Script:WrittenLines | Should -Be @(
                ''
                'Failed tests:'
                '  [-] First.fails'
                '      D:\repo\Tests\First.Tests.ps1:3'
                '      first error'
                '  [-] Second.fails'
                '      D:\repo\Tests\Second.Tests.ps1:9'
                '      second error'
            )
        }
    }
}
