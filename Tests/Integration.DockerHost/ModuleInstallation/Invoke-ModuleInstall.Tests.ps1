BeforeAll {

    # The module itself, as a script loads it: the install then crosses the module boundary a real caller does.
    Import-Module `
        ([IO.Path]::Combine($PSScriptRoot, '..', '..', '..', 'Common.PowerShell', 'Common.PowerShell.psd1')) `
        -Force
}

Describe 'Invoke-ModuleInstall' -Tag 'Integration' {

    # The base mcr.microsoft.com/powershell image has no SecretManagement,
    # and the run mounts only Pester, so the module is absent for certain.
    It 'installs an absent module and loads it' {

        # ARRANGE
        $moduleName = 'Microsoft.PowerShell.SecretManagement'

        # ACT
        Invoke-ModuleInstall -ModuleName $moduleName

        # ASSERT
        Get-Module `
            -Name $moduleName |
            Should -Not -BeNullOrEmpty
    }

    # Pester is always present in the container.
    #
    # An unchanged highest version means Install-Module never ran.
    #
    It 'does not reinstall a module that already meets the minimum version' {

        # ARRANGE
        $expectedVersion = (Get-Module `
            -ListAvailable `
            -Name Pester |
            Sort-Object Version -Descending |
            Select-Object -First 1).Version

        # ACT
        Invoke-ModuleInstall `
            -ModuleName 'Pester' `
            -MinimumVersion '5.0'

        # ASSERT
        $actualVersion = (Get-Module `
            -ListAvailable `
            -Name Pester |
            Sort-Object Version -Descending |
            Select-Object -First 1).Version

        $actualVersion | Should -Be $expectedVersion
    }
}
