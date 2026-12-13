# Integration test:
#
# runs the real Run-SshIntegrationTests.ps1, with the real Pester, over small repos,
# to prove what a whole run prints and how it exits.
#
# The repos' tests need no SSH target,
# so the suite runs without Docker.
#
BeforeAll {

    . "$PSScriptRoot\..\Fixtures\Invoke-TestRunnerOverRepos.ps1"

    $runnerPath = (Resolve-Path (
        "$PSScriptRoot\..\..\..\.github\actions\run-ssh-integration-tests\Run-SshIntegrationTests.ps1")).
        Path

    $repos = [ordered]@{
        'failing-test' = "Describe 'Sample' { It 'fails on purpose' { 1 | Should -Be 2 } }"
        'passing-test' = "Describe 'Sample' { It 'passes' { `$true | Should -BeTrue } }"
        'unloadable-file' = "throw 'cannot load'"
        'no-tests-folder' = $null
    }

    $Script:Runs = Invoke-TestRunnerOverRepos `
        -RunnerPath $runnerPath `
        -Repos $repos `
        -TestsSubfolder 'Tests\Integration.DockerTarget' `
        -WorkRoot $TestDrive
}

Describe 'Run-SshIntegrationTests.IntegrationTests' {

    Context 'a test fails' {

        It 'exits 1' {

            $Script:Runs['failing-test'].
                ExitCode |
                Should -Be 1
        }

        It 'ends by listing the failed test' {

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
                Should -Match '\[-\] test file that did not load: '
        }
    }

    Context 'the repo has no Tests\Integration.DockerTarget folder' {

        It 'exits 0' {

            $Script:Runs['no-tests-folder'].
                ExitCode |
                Should -Be 0
        }

        It 'says that there is nothing to run' {

            $Script:Runs['no-tests-folder'].
                Output |
                Should -Match 'nothing to run'
        }
    }
}
