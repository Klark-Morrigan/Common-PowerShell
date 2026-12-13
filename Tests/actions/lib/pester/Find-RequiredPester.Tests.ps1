BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Get-RequiredPesterVersion.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Find-RequiredPester.ps1"
}

Describe 'Find-RequiredPester' {

    BeforeEach {

        Mock Get-RequiredPesterVersion {
            [version] '9.8.7' }
    }

    Context 'the required version is installed beside others' {

        It 'returns the required one' {

            Mock Get-Module {
                [PSCustomObject] @{
                    Version = [version] '9.9.0'
                    ModuleBase = 'newer' }
                [PSCustomObject] @{
                    Version = [version] '9.8.7'
                    ModuleBase = 'required' }
                [PSCustomObject] @{
                    Version = [version] '3.4.0'
                    ModuleBase = 'older' } }

            (Find-RequiredPester).ModuleBase |
                Should -Be 'required'
        }
    }

    Context 'only other versions are installed' {

        It 'returns nothing' {

            Mock Get-Module { [PSCustomObject] @{
                Version = [version] '9.9.0'
                ModuleBase = 'newer' } }

            Find-RequiredPester |
                Should -BeNullOrEmpty
        }
    }

    Context 'Pester is not installed' {

        It 'returns nothing' {

            Mock Get-Module { }

            Find-RequiredPester |
                Should -BeNullOrEmpty
        }
    }

    It 'looks among every installed copy of Pester, not only the loaded one' {

        Mock Get-Module { }

        Find-RequiredPester

        Should -Invoke Get-Module `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $ListAvailable `
                    -and $Name -eq 'Pester'
            }
    }
}
