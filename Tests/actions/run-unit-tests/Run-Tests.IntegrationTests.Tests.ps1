# Integration test:
#
# runs the real Run-Tests.ps1, with the real Pester, over small repos,
# to prove what a whole run prints and how it exits.
#
BeforeAll {

    . "$PSScriptRoot\..\Fixtures\Invoke-TestRunnerOverRepos.ps1"

    $runnerPath = (Resolve-Path "$PSScriptRoot\..\..\..\.github\actions\run-unit-tests\Run-Tests.ps1").Path

    $failingSuite = "Describe 'Sample' { It 'fails on purpose' { 1 | Should -Be 2 } }"
    $passingTest = "It 'passes' { `$true | Should -BeTrue }"

    $repos = [ordered]@{
        'failing-test' = $failingSuite
        'failing-test-logged' = $failingSuite
        'passing-test' = "Describe 'Sample' { $passingTest }"
        'unloadable-file' = "throw 'cannot load'"
        'throwing-teardown' = "Describe 'Sample' { AfterAll { throw 'teardown failed' }; $passingTest }"
        'empty-file' = "Describe 'Sample' { }"
        'no-tests-folder' = $null
    }

    $Script:LogPath = Join-Path $TestDrive 'logs\run.log'

    # Unset, so a run of this suite on a GitHub runner sees the same output as anywhere else.
    $Script:Runs = Invoke-TestRunnerOverRepos `
        -RunnerPath $runnerPath `
        -Repos $repos `
        -TestsSubfolder 'Tests' `
        -WorkRoot $TestDrive `
        -ExtraArgumentsByRepo @{ 'failing-test-logged' = @('-LogPath', $Script:LogPath) } `
        -Environment @{ GITHUB_ACTIONS = $null }

    $Script:GitHubRuns = Invoke-TestRunnerOverRepos `
        -RunnerPath $runnerPath `
        -Repos ([ordered]@{ 'failing-test-on-github' = $failingSuite }) `
        -TestsSubfolder 'Tests' `
        -WorkRoot $TestDrive `
        -Environment @{ GITHUB_ACTIONS = 'true' }

    $Script:WithoutTestsRoot = & pwsh `
        -NoProfile `
        -NonInteractive `
        -File $runnerPath *>&1 |
        Out-String

    $Script:WithoutTestsRootExitCode = $LASTEXITCODE
}

Describe 'Run-Tests.IntegrationTests' {

    Context 'a test fails' {

        It 'exits 1' {

            $Script:Runs['failing-test'].
                ExitCode |
                Should -Be 1
        }

        It 'ends by listing the failed test' {

            $Script:Runs['failing-test'].
                Output |
                Should -Match 'Failures \(1\):'

            $Script:Runs['failing-test'].
                Output |
                Should -Match '\[-\] test: Sample\.fails on purpose'
        }
    }

    Context 'every test passes' {

        It 'exits 0' {

            $Script:Runs['passing-test'].
                ExitCode |
                Should -Be 0
        }

        It 'lists no failure' {

            $Script:Runs['passing-test'].
                Output |
                Should -Not -Match 'Failures \('
        }
    }

    Context 'a test file does not load' {

        It 'exits 1, though no test failed' {

            $Script:Runs['unloadable-file'].
                ExitCode |
                Should -Be 1
        }

        It 'lists the file as one that did not load' {

            $Script:Runs['unloadable-file'].
                Output |
                Should -Match '\[-\] test file that did not load: .*Sample\.Tests\.ps1'
        }
    }

    Context 'every test passes and a teardown throws' {

        It 'exits 1, though no test failed' {

            $Script:Runs['throwing-teardown'].
                ExitCode |
                Should -Be 1
        }

        It 'lists the block whose teardown threw' {

            $Script:Runs['throwing-teardown'].
                Output |
                Should -Match '\[-\] setup or teardown: Sample'
        }
    }

    Context 'the test file loads and holds no test' {

        It 'exits 0: an empty run is not a failed one' {

            $Script:Runs['empty-file'].
                ExitCode |
                Should -Be 0
        }

        It 'says that no tests ran' {

            $Script:Runs['empty-file'].
                Output |
                Should -Match 'No tests ran'
        }
    }

    Context 'the repo has no Tests folder' {

        It 'exits 0' {

            $Script:Runs['no-tests-folder'].
                ExitCode |
                Should -Be 0
        }

        It 'says that there is nothing to run' {

            $Script:Runs['no-tests-folder'].
                Output |
                Should -Match 'No unit test files found'
        }
    }

    Context 'a test fails on a GitHub runner' {

        # The annotation is what puts the failure on the pull request's line,
        # so its file and line are the point.
        It 'writes an error annotation at the failed assertion, titled and named' {

            $Script:GitHubRuns['failing-test-on-github'].
                Output |
                Should -Match (
                    '::error file=[^,]*Sample\.Tests\.ps1,line=1,title=Failed test::' +
                    'Sample\.fails on purpose%0AExpected 2, but got 1\.')
        }

        It 'still ends by listing the failed test' {

            $Script:GitHubRuns['failing-test-on-github'].
                Output |
                Should -Match '\[-\] test: Sample\.fails on purpose'
        }
    }

    Context 'a test fails off a GitHub runner' {

        It 'writes no annotation' {

            $Script:Runs['failing-test'].
                Output |
                Should -Not -Match '::error'
        }
    }

    # Without a repo to test, a run that went ahead would find nothing and pass.
    Context 'no repo root is given' {

        It 'fails' {

            $Script:WithoutTestsRootExitCode |
                Should -Not -Be 0
        }

        It 'names the missing parameter' {

            $Script:WithoutTestsRoot |
                Should -Match 'TestsRoot'
        }
    }

    Context 'a test fails and the run logs to a file' {

        It 'exits 1' {

            $Script:Runs['failing-test-logged'].
                ExitCode |
                Should -Be 1
        }

        It 'prints the failure count and the log path alone' {

            $Script:Runs['failing-test-logged'].
                Output |
                Should -Match 'Unit tests complete - 1 failed\. Log: '

            $Script:Runs['failing-test-logged'].
                Output |
                Should -Not -Match 'Failures \('
        }

        It 'writes the list of failures to the log' {

            Get-Content `
                -LiteralPath $Script:LogPath `
                -Raw |
                Should -Match 'Failures \(1\):'
        }
    }
}
