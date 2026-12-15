BeforeAll {

    . "$PSScriptRoot\..\..\..\.github\actions\lib\Test-ModuleVersionPublished.ps1"
}

Describe 'Test-ModuleVersionPublished' {

    # No test reads the progress lines; printed, they read like a real run in the suite's output.
    BeforeEach {
        Mock Write-Host {}
    }

    Context 'when the version is not on PSGallery' {

        BeforeEach {

            # Find-Module returns nothing when the exact version is absent.
            Mock Find-Module { }
        }

        It 'returns false' {

            Test-ModuleVersionPublished `
                -Name 'MyModule' `
                -Version '1.0.2' |
                Should -BeFalse
        }

        It 'queries PSGallery for the exact name and version' {

            Test-ModuleVersionPublished `
                -Name 'MyModule' `
                -Version '1.0.2' |
                Out-Null

            Should -Invoke Find-Module `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Name -eq 'MyModule' `
                        -and $RequiredVersion -eq '1.0.2' `
                        -and $Repository -eq 'PSGallery'
                }
        }
    }

    Context 'when the version is already on PSGallery' {

        BeforeEach {

            Mock Find-Module { [PSCustomObject] @{
                Name = 'MyModule'
                Version = '1.0.2' } }
        }

        It 'returns true' {

            Test-ModuleVersionPublished `
                -Name 'MyModule' `
                -Version '1.0.2' |
                Should -BeTrue
        }
    }
}
