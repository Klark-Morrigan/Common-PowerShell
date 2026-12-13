BeforeAll {
    . "$PSScriptRoot\..\.github\actions\lib\Write-PesterFailureRecap.ps1"

    # Builds the slice of a Pester run result the recap reads.
    function New-PesterResultStub {
        param(
            [object[]] $FailedTests = @(),
            [object[]] $FailedBlocks = @(),
            [object[]] $FailedContainers = @()
        )

        [pscustomobject]@{
            Failed = $FailedTests
            FailedBlocks = $FailedBlocks
            FailedContainers = $FailedContainers
        }
    }

    # Builds the slice of a Pester test file object the recap reads.
    function New-FailedContainerStub {
        param(
            [string] $Item,
            [string] $ErrorMessage
        )

        [pscustomobject]@{
            Item = [System.IO.FileInfo] $Item
            ErrorRecord = @(
                [pscustomobject]@{
                    Exception = [pscustomobject]@{
                        Message = $ErrorMessage } }
            )
        }
    }

    # Builds the slice of a Pester test or block object the recap reads: both are named by a path.
    function New-PathNamedFailureStub {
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

Describe 'Write-PesterFailureRecap' {

    BeforeEach {

        $Script:WrittenLines = [System.Collections.Generic.List[string]]::new()

        Mock Write-Host {
            $Script:WrittenLines.Add("$Object") }
    }

    Context 'nothing failed' {

        It 'writes nothing' {

            Write-PesterFailureRecap -Result (New-PesterResultStub)

            $Script:WrittenLines | Should -HaveCount 0
        }
    }

    Context 'one test failed' {

        BeforeEach {

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Remove-VmSeedIso.ISO file absent.skips Remove-Item' `
                -File 'D:\repo\Tests\Remove-VmSeedIso.Tests.ps1' `
                -StartLine 42 `
                -ErrorMessages 'Expected 0, but got 1.'

            Write-PesterFailureRecap `
                -Result (New-PesterResultStub -FailedTests $failedTest)
        }

        It 'opens with a heading that counts the failures' {

            $Script:WrittenLines |
                Should -Contain 'Failures (1):'
        }

        It 'names the test by its full path, behind the failure marker and its kind' {

            $Script:WrittenLines |
                Should -Contain '  [-] test: Remove-VmSeedIso.ISO file absent.skips Remove-Item'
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

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.fails' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 7 `
                -ErrorMessages "Expected strings to be the same.`r`nExpected: 'a'`nBut was:  'b'"

            Write-PesterFailureRecap `
                -Result (New-PesterResultStub -FailedTests $failedTest)

            $Script:WrittenLines | Should -Contain '      Expected strings to be the same.'
            $Script:WrittenLines | Should -Contain "      Expected: 'a'"
            $Script:WrittenLines | Should -Contain "      But was:  'b'"
        }
    }

    Context 'the test carries several errors' {

        It 'gives every error message' {

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.fails twice' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 7 `
                -ErrorMessages 'The test threw.', 'The teardown threw.'

            Write-PesterFailureRecap `
                -Result (New-PesterResultStub -FailedTests $failedTest)

            $Script:WrittenLines | Should -Contain '      The test threw.'
            $Script:WrittenLines | Should -Contain '      The teardown threw.'
        }
    }

    Context 'several tests failed' {

        It 'lists every test, in run order, under one heading' {

            $failedTests = @(
                New-PathNamedFailureStub `
                    -ExpandedPath 'First.fails' `
                    -File 'D:\repo\Tests\First.Tests.ps1' `
                    -StartLine 3 `
                    -ErrorMessages 'first error'
                New-PathNamedFailureStub `
                    -ExpandedPath 'Second.fails' `
                    -File 'D:\repo\Tests\Second.Tests.ps1' `
                    -StartLine 9 `
                    -ErrorMessages 'second error'
            )

            Write-PesterFailureRecap `
                -Result (New-PesterResultStub -FailedTests $failedTests)

            $Script:WrittenLines | Should -Be @(
                ''
                'Failures (2):'
                '  [-] test: First.fails'
                '      D:\repo\Tests\First.Tests.ps1:3'
                '      first error'
                '  [-] test: Second.fails'
                '      D:\repo\Tests\Second.Tests.ps1:9'
                '      second error'
            )
        }
    }

    Context 'a setup or teardown block failed' {

        It 'lists the block by its path, with where it starts and its error' {

            $failedBlock = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.with a database' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 5 `
                -ErrorMessages 'AfterAll threw.'

            Write-PesterFailureRecap `
                -Result (New-PesterResultStub -FailedBlocks $failedBlock)

            $Script:WrittenLines | Should -Be @(
                ''
                'Failures (1):'
                '  [-] setup or teardown: Suite.with a database'
                '      D:\repo\Tests\Suite.Tests.ps1:5'
                '      AfterAll threw.'
            )
        }
    }

    Context 'a test file did not load' {

        It 'lists the file by its path, with its error and no separate location' {

            $failedContainer = New-FailedContainerStub `
                -Item 'D:\repo\Tests\Broken.Tests.ps1' `
                -ErrorMessage 'Missing closing brace.'

            Write-PesterFailureRecap `
                -Result (New-PesterResultStub -FailedContainers $failedContainer)

            $Script:WrittenLines | Should -Be @(
                ''
                'Failures (1):'
                '  [-] test file that did not load: D:\repo\Tests\Broken.Tests.ps1'
                '      Missing closing brace.'
            )
        }
    }

    Context 'failures of every kind' {

        It 'lists tests, then blocks, then test files, under one count' {

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.fails' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 7 `
                -ErrorMessages 'test error'
            $failedBlock = New-PathNamedFailureStub `
                -ExpandedPath 'Suite' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 1 `
                -ErrorMessages 'block error'
            $failedContainer = New-FailedContainerStub `
                -Item 'D:\repo\Tests\Broken.Tests.ps1' `
                -ErrorMessage 'load error'

            Write-PesterFailureRecap `
                -Result (New-PesterResultStub `
                    -FailedTests $failedTest `
                    -FailedBlocks $failedBlock `
                    -FailedContainers $failedContainer)

            $Script:WrittenLines | Should -Be @(
                ''
                'Failures (3):'
                '  [-] test: Suite.fails'
                '      D:\repo\Tests\Suite.Tests.ps1:7'
                '      test error'
                '  [-] setup or teardown: Suite'
                '      D:\repo\Tests\Suite.Tests.ps1:1'
                '      block error'
                '  [-] test file that did not load: D:\repo\Tests\Broken.Tests.ps1'
                '      load error'
            )
        }
    }
}
