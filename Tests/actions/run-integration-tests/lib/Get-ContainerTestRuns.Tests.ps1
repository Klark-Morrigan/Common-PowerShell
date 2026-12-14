BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRunContract.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRelativePath.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerTestRuns.ps1"
}

Describe 'Get-ContainerTestRuns' {

    BeforeAll {
        $Script:Contract = Get-ContainerRunContract
    }

    Context 'test files and no shared test' {

        BeforeAll {

            $Script:Runs = Get-ContainerTestRuns `
                -TestFiles @(
                    [System.IO.FileInfo] 'C:\repo\Tests\Integration.DockerHost\A.Tests.ps1'
                    [System.IO.FileInfo] 'C:\repo\Tests\Integration.DockerHost\Sub\B.Tests.ps1'
                ) `
                -ResolvedRoot 'C:\repo' `
                -SharedTestFileName 'ModuleExports.Tests.ps1'
        }

        It 'lists one run per test file, in order' {

            $Script:Runs.Count | Should -Be 2
        }

        # The name heads the file's output and names it in the closing summary.
        It 'names each run by its path under the repo, with forward slashes' {

            $Script:Runs.Name | Should -Be @(
                'Tests/Integration.DockerHost/A.Tests.ps1'
                'Tests/Integration.DockerHost/Sub/B.Tests.ps1')
        }

        It 'points each run at its file where the container sees the repo' {

            $Script:Runs.TestPath | Should -Be @(
                "$($Script:Contract.RepoPath)/Tests/Integration.DockerHost/A.Tests.ps1"
                "$($Script:Contract.RepoPath)/Tests/Integration.DockerHost/Sub/B.Tests.ps1")
        }

        It 'gives no run a module root' {

            $Script:Runs.ModuleTestsRoot | Should -Be @('', '')
        }
    }

    Context 'test files and a module' {

        BeforeAll {

            $Script:Runs = Get-ContainerTestRuns `
                -TestFiles @([System.IO.FileInfo] 'C:\repo\Tests\Integration.DockerHost\A.Tests.ps1') `
                -ResolvedRoot 'C:\repo' `
                -SharedTestFileName 'ModuleExports.Tests.ps1' `
                -ModuleDirName 'My.Module'
        }

        It 'runs the shared test last' {

            $Script:Runs.Count | Should -Be 2
            $Script:Runs[1].Name | Should -Be 'ModuleExports.Tests.ps1 (shared)'
        }

        It 'points the shared test at the mount of this action''s folder' {

            $Script:Runs[1].TestPath |
                Should -Be "$($Script:Contract.SharedTestsPath)/ModuleExports.Tests.ps1"
        }

        It 'tells the shared test where the container sees the module' {

            $Script:Runs[1].ModuleTestsRoot |
                Should -Be "$($Script:Contract.RepoPath)/My.Module"
        }
    }

    Context 'a module and no test file' {

        It 'lists the shared test alone' {

            $runs = Get-ContainerTestRuns `
                -ResolvedRoot 'C:\repo' `
                -SharedTestFileName 'ModuleExports.Tests.ps1' `
                -ModuleDirName 'My.Module'

            $runs.Count | Should -Be 1
            $runs[0].Name | Should -Be 'ModuleExports.Tests.ps1 (shared)'
        }
    }

    Context 'nothing to run' {

        It 'returns an empty list' {

            $runs = Get-ContainerTestRuns `
                -ResolvedRoot 'C:\repo' `
                -SharedTestFileName 'ModuleExports.Tests.ps1'

            $runs.Count | Should -Be 0
        }
    }
}
