BeforeAll {

    . "$PSScriptRoot\..\..\Common.PowerShell\Private\ModuleInstallation\Import-ModuleIntoGlobalScope.ps1"

    function New-LoadedModuleStub {
        param([Version] $Version)

        [PSCustomObject] @{
            Name = 'Foo'
            Version = $Version }
    }
}

Describe 'Import-ModuleIntoGlobalScope' {

    BeforeEach {

        Mock Import-Module {}
        Mock Remove-Module {}
        Mock Write-Host {}

        # Nothing loaded unless a case says otherwise.
        Mock Get-Module {}
    }

    It 'loads a module nothing has loaded into the global scope, running it fresh' {

        # ARRANGE

        # ACT
        Import-ModuleIntoGlobalScope `
            -Name 'Foo' `
            -Version '1.0.0'

        # ASSERT
        Should -Invoke Import-Module `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Name -eq 'Foo' `
                -and $Global `
                -and $Force `
                -and $ErrorAction -eq 'Stop'
            }
    }

    It 'unloads nothing when nothing is loaded' {

        # ARRANGE

        # ACT
        Import-ModuleIntoGlobalScope `
            -Name 'Foo' `
            -Version '1.0.0'

        # ASSERT
        Should -Invoke Remove-Module `
            -Times 0
    }

    # A module another module pulled in through RequiredModules is loaded,
    # yet out of the caller's sight until imported into the global scope.
    It ('imports the only loaded copy into the global scope when it is the version to load, ' +
        'without running it again') {

        # ARRANGE
        Mock Get-Module { New-LoadedModuleStub -Version '1.0.0' }

        $expectedVersion = [Version]'1.0.0'

        # ACT
        Import-ModuleIntoGlobalScope `
            -Name 'Foo' `
            -Version '1.0.0'

        # ASSERT
        Should -Invoke Import-Module `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Global `
                -and $RequiredVersion -eq $expectedVersion `
                -and -not $Force `
                -and $ErrorAction -eq 'Stop'
            }
    }

    It 'keeps the only loaded copy when it is the version to load' {

        # ARRANGE
        Mock Get-Module { New-LoadedModuleStub -Version '1.0.0' }

        # ACT
        Import-ModuleIntoGlobalScope `
            -Name 'Foo' `
            -Version '1.0.0'

        # ASSERT
        Should -Invoke Remove-Module `
            -Times 0
    }

    # An older and a newer copy both loaded make command resolution depend on load order.
    It 'unloads a loaded copy of another version' {

        # ARRANGE
        Mock Get-Module { New-LoadedModuleStub -Version '0.9.0' }

        # ACT
        Import-ModuleIntoGlobalScope `
            -Name 'Foo' `
            -Version '1.0.0'

        # ASSERT
        Should -Invoke Remove-Module `
            -Times 1 `
            -Exactly
    }

    It 'loads the version fresh after unloading another' {

        # ARRANGE
        Mock Get-Module { New-LoadedModuleStub -Version '0.9.0' }

        # ACT
        Import-ModuleIntoGlobalScope `
            -Name 'Foo' `
            -Version '1.0.0'

        # ASSERT
        Should -Invoke Import-Module `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Global -and $Force
            }
    }

    # Even a loaded copy of the right version is not safe beside another one.
    It 'unloads every loaded copy when several are loaded' {

        # ARRANGE
        Mock Get-Module {
            @(
                (New-LoadedModuleStub -Version '1.0.0'),
                (New-LoadedModuleStub -Version '0.9.0')
            ) }

        # ACT
        Import-ModuleIntoGlobalScope `
            -Name 'Foo' `
            -Version '1.0.0'

        # ASSERT

        # Pester counts one Remove-Module call per pipeline item.
        Should -Invoke Remove-Module `
            -Times 2 `
            -Exactly
    }

    It 'names the copies it unloads and the version it loads' {

        # ARRANGE
        Mock Get-Module {
            @(
                (New-LoadedModuleStub -Version '1.0.0'),
                (New-LoadedModuleStub -Version '0.9.0')
            ) }

        $expectedLine = 'Unloading Foo 1.0.0, 0.9.0 to load 1.0.0'

        # ACT
        Import-ModuleIntoGlobalScope `
            -Name 'Foo' `
            -Version '1.0.0'

        # ASSERT
        Should -Invoke Write-Host `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Object -eq $expectedLine
            }
    }

    It 'logs nothing when it unloads nothing' {

        # ARRANGE
        Mock Get-Module { New-LoadedModuleStub -Version '1.0.0' }

        # ACT
        Import-ModuleIntoGlobalScope `
            -Name 'Foo' `
            -Version '1.0.0'

        # ASSERT
        Should -Invoke Write-Host `
            -Times 0
    }
}
