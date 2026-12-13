BeforeAll {
    . "$PSScriptRoot\..\.github\actions\lib\Get-PesterFailureCount.ps1"

    # Builds the slice of a Pester run result the count reads.
    function New-PesterResultStub {
        param(
            [int] $FailedCount,
            [int] $FailedBlocksCount,
            [int] $FailedContainersCount,
            [int] $TotalCount
        )

        [pscustomobject]@{
            FailedCount = $FailedCount
            FailedBlocksCount = $FailedBlocksCount
            FailedContainersCount = $FailedContainersCount
            TotalCount = $TotalCount
        }
    }
}

Describe 'Get-PesterFailureCount' {

    Context 'every test passed' {

        It 'returns zero' {

            $result = New-PesterResultStub -TotalCount 12

            Get-PesterFailureCount -Result $result |
                Should -Be 0
        }
    }

    Context 'no test was found and every test file loaded' {

        It 'returns zero, since an empty run is not a failed one' {

            $result = New-PesterResultStub -TotalCount 0

            Get-PesterFailureCount -Result $result |
                Should -Be 0
        }
    }

    Context 'no test was found because a test file did not load' {

        It 'counts the test file' {

            $result = New-PesterResultStub `
                -TotalCount 0 `
                -FailedContainersCount 1

            Get-PesterFailureCount -Result $result |
                Should -Be 1
        }
    }

    Context 'every test passed and a teardown threw' {

        It 'counts the block' {

            $result = New-PesterResultStub `
                -TotalCount 12 `
                -FailedBlocksCount 1

            Get-PesterFailureCount -Result $result |
                Should -Be 1
        }
    }

    Context 'failures of every kind' {

        It 'adds tests, blocks and test files' {

            $result = New-PesterResultStub `
                -TotalCount 12 `
                -FailedCount 3 `
                -FailedBlocksCount 2 `
                -FailedContainersCount 1

            Get-PesterFailureCount -Result $result |
                Should -Be 6
        }
    }
}
