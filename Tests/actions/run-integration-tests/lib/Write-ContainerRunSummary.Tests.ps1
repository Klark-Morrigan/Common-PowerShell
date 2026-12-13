BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRunContract.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Write-ContainerRunSummary.ps1"
}

Describe 'Write-ContainerRunSummary' {

    BeforeAll {

        $contract = Get-ContainerRunContract

        $Script:TestsFailed = $contract.TestsFailedExitCode
        $Script:CouldNotRun = $contract.CouldNotRunExitCode
    }

    BeforeEach {

        $Script:WrittenLines = [System.Collections.Generic.List[string]]::new()

        Mock Write-Host {
            $Script:WrittenLines.Add("$Object")
        }
    }

    Context 'every test file passed' {

        BeforeEach {

            $Script:ExitCode = Write-ContainerRunSummary -ExitCodesByName ([ordered]@{
                    'A.Tests.ps1' = 0
                    'B.Tests.ps1' = 0
                })
        }

        It 'returns 0' {

            $Script:ExitCode | Should -Be 0
        }

        It 'says that everything passed' {

            $Script:WrittenLines | Should -Be @('', 'All integration tests passed.')
        }
    }

    Context 'test files with failed tests' {

        BeforeEach {

            $Script:ExitCode = Write-ContainerRunSummary -ExitCodesByName ([ordered]@{
                    'A.Tests.ps1' = $Script:TestsFailed
                    'B.Tests.ps1' = 0
                    'C.Tests.ps1' = $Script:TestsFailed
                })
        }

        It 'returns 1' {

            $Script:ExitCode | Should -Be 1
        }

        It 'counts and names them, in run order, behind the failure marker' {

            $Script:WrittenLines | Should -Be @(
                ''
                '2 integration test file(s) failed:'
                '  [-] A.Tests.ps1'
                '  [-] C.Tests.ps1'
            )
        }
    }

    Context 'test files whose run could not happen' {

        BeforeEach {

            $Script:ExitCode = Write-ContainerRunSummary -ExitCodesByName ([ordered]@{
                    'A.Tests.ps1' = $Script:CouldNotRun
                    'B.Tests.ps1' = 0
                    'C.Tests.ps1' = 125
                    'D.Tests.ps1' = 1
                })
        }

        It 'returns 1: a run that could not happen proves nothing' {

            $Script:ExitCode | Should -Be 1
        }

        It 'names them apart from failed tests, each with its exit code' {

            $Script:WrittenLines | Should -Be @(
                ''
                '3 integration test file(s) could not run:'
                "  [!] A.Tests.ps1 (exit code $($Script:CouldNotRun))"
                '  [!] C.Tests.ps1 (exit code 125)'
                '  [!] D.Tests.ps1 (exit code 1)'
            )
        }
    }

    Context 'both kinds at once' {

        It 'lists failed tests first, then the runs that could not happen' {

            $exitCode = Write-ContainerRunSummary -ExitCodesByName ([ordered]@{
                    'A.Tests.ps1' = 125
                    'B.Tests.ps1' = $Script:TestsFailed
                })

            $exitCode | Should -Be 1

            $Script:WrittenLines | Should -Be @(
                ''
                '1 integration test file(s) failed:'
                '  [-] B.Tests.ps1'
                '1 integration test file(s) could not run:'
                '  [!] A.Tests.ps1 (exit code 125)'
            )
        }
    }

    Context 'nothing ran' {

        It 'returns 0 and says that everything passed' {

            Write-ContainerRunSummary `
                -ExitCodesByName ([ordered]@{}) |
                Should -Be 0

            $Script:WrittenLines |
                Should -Contain 'All integration tests passed.'
        }
    }
}
