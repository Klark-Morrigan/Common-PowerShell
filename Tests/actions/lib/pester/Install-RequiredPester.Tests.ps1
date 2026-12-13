BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Get-RequiredPesterVersion.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Find-RequiredPester.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Install-RequiredPester.ps1"
}

Describe 'Install-RequiredPester' {

    BeforeEach {

        Mock Get-RequiredPesterVersion {
            [version] '9.8.7' }

        Mock Install-Module { }
        Mock Write-Host { }
    }

    Context 'the required version is already installed' {

        BeforeEach {

            Mock Find-RequiredPester { [PSCustomObject] @{
                ModuleBase = 'installed' } }
        }

        It 'returns the installed module' {

            (Install-RequiredPester).ModuleBase |
                Should -Be 'installed'
        }

        It 'downloads nothing' {

            Install-RequiredPester

            Should -Invoke Install-Module `
                -Times 0 `
                -Exactly
        }
    }

    Context 'the required version is missing' {

        BeforeEach {

            $Script:FindCalls = 0

            # Missing on the first look, present once the install has run.
            Mock Find-RequiredPester {

                $Script:FindCalls++

                if ($Script:FindCalls -gt 1) {

                    [PSCustomObject] @{
                        ModuleBase = 'freshly installed' }
                }
            }
        }

        It 'installs exactly the required version, for the current user' {

            Install-RequiredPester

            Should -Invoke Install-Module `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Name -eq 'Pester' `
                        -and $RequiredVersion -eq [version] '9.8.7' `
                        -and $Scope -eq 'CurrentUser'
                }
        }

        It 'returns the module it installed' {

            (Install-RequiredPester).ModuleBase |
                Should -Be 'freshly installed'
        }

        It 'says that it installs' {

            Install-RequiredPester

            Should -Invoke Write-Host `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Object -like '*9.8.7*installing*'
                }
        }
    }

    Context 'the required version is still missing after the install' {

        It 'throws, naming the version' {

            Mock Find-RequiredPester { }

            { Install-RequiredPester } |
                Should -Throw '*9.8.7*'
        }
    }
}
