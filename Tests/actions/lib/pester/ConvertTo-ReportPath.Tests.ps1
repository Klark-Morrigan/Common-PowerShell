BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\ConvertTo-ReportPath.ps1"
}

Describe 'ConvertTo-ReportPath' {

    Context 'the run saw the repo where the reader does' {

        It 'returns the path unchanged when no roots are given' {

            ConvertTo-ReportPath -Path 'D:\repo\Tests\Suite.Tests.ps1' |
                Should -Be 'D:\repo\Tests\Suite.Tests.ps1'
        }

        It 'returns the path unchanged when only one root is given' {

            ConvertTo-ReportPath `
                -Path '/repo/Tests/Suite.Tests.ps1' `
                -RunRoot '/repo' |
                Should -Be '/repo/Tests/Suite.Tests.ps1'
        }
    }

    Context 'the run saw the repo mounted in a Linux container, and the reader is on Linux' {

        It 'puts the path under the reader''s root' {

            ConvertTo-ReportPath `
                -Path '/repo/Tests/Integration.DockerHost/Suite.Tests.ps1' `
                -RunRoot '/repo' `
                -ReportRoot '/home/runner/work/Repo/Repo' |
                Should -Be '/home/runner/work/Repo/Repo/Tests/Integration.DockerHost/Suite.Tests.ps1'
        }
    }

    Context 'the run saw the repo mounted in a Linux container, and the reader is on Windows' {

        It 'puts the path under the reader''s root, with the reader''s separators' {

            ConvertTo-ReportPath `
                -Path '/repo/Tests/Integration.DockerHost/Suite.Tests.ps1' `
                -RunRoot '/repo' `
                -ReportRoot 'D:\a\Repo\Repo' |
                Should -Be 'D:\a\Repo\Repo\Tests\Integration.DockerHost\Suite.Tests.ps1'
        }
    }

    Context 'the run saw the repo on Windows, and the reader is on Linux' {

        It 'puts the path under the reader''s root, with the reader''s separators' {

            ConvertTo-ReportPath `
                -Path 'C:\work\Repo\Tests\Suite.Tests.ps1' `
                -RunRoot 'C:\work\Repo' `
                -ReportRoot '/home/runner/work/Repo/Repo' |
                Should -Be '/home/runner/work/Repo/Repo/Tests/Suite.Tests.ps1'
        }
    }

    Context 'a root is given with a trailing separator' {

        It 'adds no second separator' {

            ConvertTo-ReportPath `
                -Path '/repo/Tests/Suite.Tests.ps1' `
                -RunRoot '/repo/' `
                -ReportRoot '/work/Repo/' |
                Should -Be '/work/Repo/Tests/Suite.Tests.ps1'
        }
    }

    Context 'the path is outside the run''s root' {

        It 'returns a path under another mount unchanged' {

            ConvertTo-ReportPath `
                -Path '/shared/ModuleExports.Tests.ps1' `
                -RunRoot '/repo' `
                -ReportRoot '/work/Repo' |
                Should -Be '/shared/ModuleExports.Tests.ps1'
        }

        It 'returns a path that only starts with the same letters unchanged' {

            ConvertTo-ReportPath `
                -Path '/repository/Tests/Suite.Tests.ps1' `
                -RunRoot '/repo' `
                -ReportRoot '/work/Repo' |
                Should -Be '/repository/Tests/Suite.Tests.ps1'
        }
    }

    Context 'there is no path' {

        It 'returns an empty path' {

            ConvertTo-ReportPath `
                -Path '' `
                -RunRoot '/repo' `
                -ReportRoot '/work/Repo' |
                Should -Be ''
        }
    }
}
