BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRunContract.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\New-ContainerPesterScript.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Invoke-ContainerTestRun.ps1"

    # Stands in for the docker executable, so the suite needs no Docker.
    function docker { }
}

Describe 'Invoke-ContainerTestRun' {

    BeforeEach {

        $Script:ContainerExitCode = 0

        Mock New-ContainerPesterScript {
            'the container script' }

        # A native command leaves its exit code in $LASTEXITCODE, so the stand-in does too.
        Mock docker {
            $Script:DockerArguments = $args
            $global:LASTEXITCODE = $Script:ContainerExitCode
        }
    }

    Context 'starting the container' {

        BeforeEach {

            Invoke-ContainerTestRun `
                -TestPath '/repo/Tests/Integration.DockerHost/Foo.Tests.ps1' `
                -DockerImage 'example/powershell:1.2' `
                -Mounts ([ordered]@{
                    '/repo' = 'C:\repo'
                    '/actions-lib' = 'C:\lib'
                })
        }

        It 'runs a container that is removed when it ends' {

            $Script:DockerArguments[0..1] |
                Should -Be @(
                    'run',
                    '--rm')
        }

        It 'mounts every host path at its container path' {

            ($Script:DockerArguments `
                -join ' ') |
                Should -BeLike '*--volume C:\repo:/repo --volume C:\lib:/actions-lib*'
        }

        It 'hands over whether the host is a GitHub runner, so failures are annotated there' {

            ($Script:DockerArguments `
                -join ' ') |
                Should -BeLike '*--env GITHUB_ACTIONS*'
        }

        It 'runs the script in PowerShell, in the image it is given' {

            $Script:DockerArguments[-4..-1] |
                Should -Be @(
                    'example/powershell:1.2',
                    'pwsh',
                    '-Command',
                    'the container script')
        }

        It 'builds the script for the test file' {

            Should -Invoke New-ContainerPesterScript `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $TestPath -eq '/repo/Tests/Integration.DockerHost/Foo.Tests.ps1' `
                        -and $ModuleTestsRoot -eq ''
                }
        }

        # The script needs it to name a failure's file as the host knows it.
        It 'tells the script where the host keeps the repo' {

            Should -Invoke New-ContainerPesterScript `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $HostRepoRoot -eq 'C:\repo'
                }
        }
    }

    Context 'a module tests root' {

        It 'passes it on to the script' {

            Invoke-ContainerTestRun `
                -TestPath '/shared/ModuleExports.Tests.ps1' `
                -DockerImage 'example/powershell:1.2' `
                -Mounts @{ '/repo' = 'C:\repo' } `
                -ModuleTestsRoot '/repo/My.Module'

            Should -Invoke New-ContainerPesterScript `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $ModuleTestsRoot -eq '/repo/My.Module'
                }
        }
    }

    # Without the repo's mount, the script could not tell where the host keeps the repo,
    # and every failure would be reported at a path that exists only in the container.
    Context 'the mounts leave out the repo' {

        It 'throws before starting a container' {

            { Invoke-ContainerTestRun `
                -TestPath '/repo/Tests/Integration.DockerHost/Foo.Tests.ps1' `
                -DockerImage 'example/powershell:1.2' `
                -Mounts @{ '/actions-lib' = 'C:\lib' } } |
                Should -Throw '*/repo*'

            Should -Invoke docker `
                -Times 0 `
                -Exactly
        }
    }

    Context 'the container exits' {

        It 'returns the exit code <_> it ended on' -ForEach 0, 3, 4, 125 {

            $Script:ContainerExitCode = $_

            Invoke-ContainerTestRun `
                -TestPath '/repo/Tests/Integration.DockerHost/Foo.Tests.ps1' `
                -DockerImage 'example/powershell:1.2' `
                -Mounts @{ '/repo' = 'C:\repo' } |
                Should -Be $_
        }
    }
}
