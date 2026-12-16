BeforeAll {

    . "$PSScriptRoot\..\..\Common.PowerShell\Private\ModuleInstallation\Get-HighestInstalledModule.ps1"
}

Describe 'Get-HighestInstalledModule' {

    It 'returns the highest of the installed versions' {

        # ARRANGE
        Mock Get-Module {
            @(
                [PSCustomObject] @{
                    Name = 'Foo'
                    Version = [Version]'0.8.0' },

                [PSCustomObject] @{
                    Name = 'Foo'
                    Version = [Version]'1.1.0' }
            ) } `
            -ParameterFilter {
                $ListAvailable -and `
                $Name -eq 'Foo' }

        $expectedVersion = [Version]'1.1.0'

        # ACT
        $actualModule = Get-HighestInstalledModule -Name 'Foo'

        # ASSERT
        $actualModule.Version | Should -Be $expectedVersion
    }

    It 'returns nothing when no copy is installed' {

        # ARRANGE
        Mock Get-Module {}

        # ACT
        $actualModule = Get-HighestInstalledModule -Name 'Foo'

        # ASSERT
        $actualModule | Should -BeNullOrEmpty
    }
}
