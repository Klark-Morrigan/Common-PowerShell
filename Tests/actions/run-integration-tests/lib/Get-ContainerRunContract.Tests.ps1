BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRunContract.ps1"
}

Describe 'Get-ContainerRunContract' {

    It 'gives every mount an absolute container path' {

        # ARRANGE

        # ACT
        $actualContract = Get-ContainerRunContract

        # ASSERT
        $actualMountPaths = @(
            $actualContract.RepoPath
            $actualContract.SharedTestsPath
            $actualContract.ActionsLibPath
            $actualContract.ModulesPath
            $actualContract.CommonPowerShellPath
        )

        $actualMountPaths | Should -Match '^/[^/]'
    }

    It 'gives every mount a path of its own, so no mount hides another' {

        # ARRANGE

        # ACT
        $actualContract = Get-ContainerRunContract

        # ASSERT
        $actualMountPaths = @(
            $actualContract.RepoPath
            $actualContract.SharedTestsPath
            $actualContract.ActionsLibPath
            $actualContract.ModulesPath
            $actualContract.CommonPowerShellPath
        )

        ($actualMountPaths |
            Sort-Object -Unique).
            Count |
            Should -Be $actualMountPaths.Count
    }

    It 'tells failed tests apart from a run that could not happen' {

        # ARRANGE

        # ACT
        $actualContract = Get-ContainerRunContract

        # ASSERT
        $actualContract.
            TestsFailedExitCode |
            Should -Not -Be $actualContract.CouldNotRunExitCode
    }

    # 0 is a pass,
    # and 1 is what PowerShell itself exits with on an error nothing caught:
    # neither may stand for failed tests.
    It 'keeps both exit codes clear of 0 and 1' {

        # ARRANGE

        # ACT
        $actualContract = Get-ContainerRunContract

        # ASSERT
        $actualContract.
            TestsFailedExitCode |
            Should -BeGreaterThan 1

        $actualContract.
            CouldNotRunExitCode |
            Should -BeGreaterThan 1
    }
}
