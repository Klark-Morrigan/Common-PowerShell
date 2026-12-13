BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\ConvertTo-ReportPath.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Get-PesterFailureLocation.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Get-PesterFailures.ps1"

    function New-ErrorRecordStub {
        param(
            [string] $Message
        )

        [System.Management.Automation.ErrorRecord]::new(
            [Exception]::new($Message),
            'Stub',
            [System.Management.Automation.ErrorCategory]::NotSpecified,
            $null)
    }

    # Builds the slice of a Pester test or block the failure list reads:
    # both are named by a path.
    function New-PathNamedFailureStub {
        param(
            [string] $ExpandedPath,
            [string] $File,
            [int] $StartLine,
            [string[]] $ErrorMessages = @()
        )

        [PSCustomObject] @{
            ExpandedPath = $ExpandedPath
            ScriptBlock = [PSCustomObject] @{
                File = $File
                StartPosition = [PSCustomObject] @{ StartLine = $StartLine }
            }
            ErrorRecord = @(
                foreach ($message in $ErrorMessages) {
                    New-ErrorRecordStub -Message $message
                }
            )
        }
    }

    # Builds the slice of a Pester test file the failure list reads.
    function New-FailedContainerStub {
        param(
            [string] $Item,
            [string] $ErrorMessage
        )

        [PSCustomObject] @{
            Item = [System.IO.FileInfo] $Item
            ErrorRecord = @(New-ErrorRecordStub -Message $ErrorMessage)
        }
    }

    # Builds the slice of a Pester run result the failure list reads.
    function New-RunResultStub {
        param(
            [object[]] $FailedTests = @(),
            [object[]] $FailedBlocks = @(),
            [object[]] $FailedContainers = @()
        )

        [PSCustomObject] @{
            Failed = $FailedTests
            FailedBlocks = $FailedBlocks
            FailedContainers = $FailedContainers
        }
    }
}

Describe 'Get-PesterFailures' {

    BeforeEach {

        # Echoes the fallback, so each test sees which fallback the failure list passed.
        Mock Get-PesterFailureLocation { [PSCustomObject] @{
            File = $FallbackFile
            Line = $FallbackLine } }
    }

    Context 'nothing failed' {

        # Also the shape of a run that found no test with every test file loaded:
        # an empty run is not a failed one.
        It 'returns an empty list' {

            $failures = Get-PesterFailures `
                -Result (New-RunResultStub)

            $failures.
                Count |
                Should -Be 0
        }
    }

    Context 'a test failed' {

        BeforeEach {

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.context.fails' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 7 `
                -ErrorMessages 'Expected 0, but got 1.'

            $Script:Failure = (Get-PesterFailures `
                -Result (New-RunResultStub `
                    -FailedTests $failedTest))[0]
        }

        It 'calls it a test' {

            $Script:Failure.
                Kind |
                Should -Be 'test'
        }

        It 'names it by its full path' {

            $Script:Failure.
                Name |
                Should -Be 'Suite.context.fails'
        }

        It 'falls back to where the test starts for its place' {

            $Script:Failure.
                File |
                Should -Be 'D:\repo\Tests\Suite.Tests.ps1'

            $Script:Failure.
                Line |
                Should -Be 7
        }

        It 'carries the error message' {

            $Script:Failure.
                Messages |
                Should -Be @('Expected 0, but got 1.')
        }
    }

    Context 'the error names a place' {

        It 'takes the place from the error' {

            Mock Get-PesterFailureLocation { [PSCustomObject] @{
                File = 'D:\repo\Module\Code.ps1'
                Line = 99 } }

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.fails' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 7 `
                -ErrorMessages 'boom'

            $failure = (Get-PesterFailures `
                -Result (New-RunResultStub `
                    -FailedTests $failedTest))[0]

            $failure.
                File |
                Should -Be 'D:\repo\Module\Code.ps1'

            $failure.
                Line |
                Should -Be 99
        }
    }

    Context 'an error message spans several lines' {

        It 'carries one entry per line' {

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.fails' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 7 `
                -ErrorMessages "Expected strings to be the same.`r`nExpected: 'a'`nBut was:  'b'"

            $failure = (Get-PesterFailures `
                -Result (New-RunResultStub `
                    -FailedTests $failedTest))[0]

            $failure.
                Messages |
                Should -Be @(
                    'Expected strings to be the same.'
                    "Expected: 'a'"
                    "But was:  'b'"
            )
        }
    }

    Context 'a failure carries several errors' {

        It 'carries the message of each' {

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.fails twice' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 7 `
                -ErrorMessages 'The test threw.', 'The teardown threw.'

            $failure = (Get-PesterFailures `
                -Result (New-RunResultStub `
                    -FailedTests $failedTest))[0]

            $failure.
                Messages |
                Should -Be @(
                    'The test threw.'
                    'The teardown threw.'
            )
        }
    }

    Context 'a failure carries no error' {

        It 'carries no message, and still names the failure' {

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.never ran' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 7

            $failure = (Get-PesterFailures `
                -Result (New-RunResultStub `
                    -FailedTests $failedTest))[0]

            $failure.
                Name |
                Should -Be 'Suite.never ran'

            $failure.
                Messages.
                Count |
                Should -Be 0
        }
    }

    Context 'a setup or teardown block failed' {

        It 'lists the block by its path, from where it starts' {

            $failedBlock = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.with a database' `
                -File 'D:\repo\Tests\Suite.Tests.ps1' `
                -StartLine 5 `
                -ErrorMessages 'AfterAll threw.'

            $failure = (Get-PesterFailures `
                -Result (New-RunResultStub `
                    -FailedBlocks $failedBlock))[0]

            $failure.
                Kind |
                Should -Be 'setup or teardown'

            $failure.
                Name |
                Should -Be 'Suite.with a database'

            $failure.
                File |
                Should -Be 'D:\repo\Tests\Suite.Tests.ps1'

            $failure.
                Line |
                Should -Be 5

            $failure.
                Messages |
                Should -Be @('AfterAll threw.')
        }
    }

    Context 'a test file did not load' {

        It 'lists the file by its path, which is also its place' {

            $failedContainer = New-FailedContainerStub `
                -Item 'D:\repo\Tests\Broken.Tests.ps1' `
                -ErrorMessage 'Missing closing brace.'

            $failure = (Get-PesterFailures `
                -Result (New-RunResultStub `
                    -FailedContainers $failedContainer))[0]

            $failure.
                Kind |
                Should -Be 'test file that did not load'

            $failure.
                Name |
                Should -Be 'D:\repo\Tests\Broken.Tests.ps1'

            $failure.
                File |
                Should -Be 'D:\repo\Tests\Broken.Tests.ps1'

            $failure.
                Line |
                Should -Be 0

            $failure.
                Messages |
                Should -Be @('Missing closing brace.')
        }
    }

    Context 'failures of every kind' {

        It 'lists tests, then blocks, then test files' {

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.fails' `
                -File 'a.ps1' `
                -StartLine 1

            $failedBlock = New-PathNamedFailureStub `
                -ExpandedPath 'Suite' `
                -File 'a.ps1' `
                -StartLine 1

            $failedContainer = New-FailedContainerStub `
                -Item 'D:\repo\Tests\Broken.Tests.ps1' `
                -ErrorMessage 'x'

            $result = New-RunResultStub `
                -FailedTests $failedTest `
                -FailedBlocks $failedBlock `
                -FailedContainers $failedContainer

            $failures = Get-PesterFailures `
                -Result $result

            $failures.
                Kind |
                Should -Be @('test', 'setup or teardown', 'test file that did not load')
        }
    }

    Context 'the run saw the repo under another root than the reader does' {

        BeforeEach {

            # Marks what it was given, so each test sees which paths were converted, and with which roots.
            Mock ConvertTo-ReportPath { "converted from $RunRoot to $ReportRoot`: $Path" }
        }

        It 'gives the place of a failed test as the reader knows it' {

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.fails' `
                -File '/repo/Tests/Suite.Tests.ps1' `
                -StartLine 7 `
                -ErrorMessages 'boom'

            $failure = (Get-PesterFailures `
                -Result (New-RunResultStub -FailedTests $failedTest) `
                -RunRoot '/repo' `
                -ReportRoot '/work/Repo')[0]

            $failure.
                File |
                Should -Be 'converted from /repo to /work/Repo: /repo/Tests/Suite.Tests.ps1'
        }

        It 'leaves the name of a failed test alone: it is no path' {

            $failedTest = New-PathNamedFailureStub `
                -ExpandedPath 'Suite.fails' `
                -File '/repo/Tests/Suite.Tests.ps1' `
                -StartLine 7

            $failure = (Get-PesterFailures `
                -Result (New-RunResultStub -FailedTests $failedTest) `
                -RunRoot '/repo' `
                -ReportRoot '/work/Repo')[0]

            $failure.
                Name |
                Should -Be 'Suite.fails'
        }

        It 'gives both the name and the place of a test file that did not load as the reader knows them' {

            $failedContainer = New-FailedContainerStub `
                -Item '/repo/Tests/Broken.Tests.ps1' `
                -ErrorMessage 'Missing closing brace.'

            $failure = (Get-PesterFailures `
                -Result (New-RunResultStub -FailedContainers $failedContainer) `
                -RunRoot '/repo' `
                -ReportRoot '/work/Repo')[0]

            $failure.
                Name |
                Should -BeLike 'converted from /repo to /work/Repo: *Broken.Tests.ps1'

            $failure.
                File |
                Should -Be $failure.Name
        }
    }

    Context 'Pester returned no result' {

        It 'throws, since nothing can be said about the run' {

            { Get-PesterFailures `
                -Result $null } |
                Should -Throw '*no result*'
        }
    }
}
