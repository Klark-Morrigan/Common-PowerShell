BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRunContract.ps1"
}

Describe 'Get-ContainerRunContract' {

    BeforeAll {

        $Script:Contract = Get-ContainerRunContract
    }

    It 'gives every mount an absolute container path' {

        $mountPaths = @(
            $Script:Contract.RepoPath
            $Script:Contract.SharedTestsPath
            $Script:Contract.ActionsLibPath
            $Script:Contract.ModulesPath
        )

        $mountPaths | Should -Match '^/[^/]'
    }

    It 'gives every mount a path of its own, so no mount hides another' {

        $mountPaths = @(
            $Script:Contract.RepoPath
            $Script:Contract.SharedTestsPath
            $Script:Contract.ActionsLibPath
            $Script:Contract.ModulesPath
        )

        ($mountPaths |
            Sort-Object -Unique).
            Count |
            Should -Be $mountPaths.Count
    }

    It 'tells failed tests apart from a run that could not happen' {

        $Script:Contract.
            TestsFailedExitCode |
            Should -Not -Be $Script:Contract.CouldNotRunExitCode
    }

    # 0 is a pass,
    # and 1 is what PowerShell itself exits with on an error nothing caught:
    # neither may stand for failed tests.
    It 'keeps both exit codes clear of 0 and 1' {

        $Script:Contract.
            TestsFailedExitCode |
            Should -BeGreaterThan 1

        $Script:Contract.
            CouldNotRunExitCode |
            Should -BeGreaterThan 1
    }
}
