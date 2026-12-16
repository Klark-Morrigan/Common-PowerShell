BeforeAll {

    . "$PSScriptRoot\..\..\Common.PowerShell\Private\ModuleInstallation\Get-HighestInstalledModule.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Private\ModuleInstallation\Import-ModuleIntoGlobalScope.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Private\ModuleInstallation\Install-GalleryModule.ps1"
    . "$PSScriptRoot\..\..\Common.PowerShell\Public\ModuleInstallation\Invoke-ModuleInstall.ps1"

    function New-InstalledModuleStub {
        param([Version] $Version)

        [PSCustomObject] @{
            Name = 'Foo'
            Version = $Version }
    }
}

Describe 'Invoke-ModuleInstall' {

    BeforeEach {

        Mock Install-GalleryModule {}
        Mock Import-ModuleIntoGlobalScope {}
        Mock Write-Host {}

        # Nothing installed unless a case says otherwise.
        Mock Get-HighestInstalledModule {}
    }

    It 'installs a module that has no installed copy' {

        # ARRANGE
        $expectedVersion = [Version]'1.0.0'

        # ACT
        Invoke-ModuleInstall `
            -ModuleName 'Foo' `
            -MinimumVersion '1.0.0'

        # ASSERT
        Should -Invoke Install-GalleryModule `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Name -eq 'Foo' `
                -and $MinimumVersion -eq $expectedVersion
            }
    }

    It 'installs when the installed copy is below the minimum version' {

        # ARRANGE
        Mock Get-HighestInstalledModule {
            New-InstalledModuleStub -Version '0.9.0' }

        # ACT
        Invoke-ModuleInstall `
            -ModuleName 'Foo' `
            -MinimumVersion '1.0.0'

        # ASSERT
        Should -Invoke Install-GalleryModule `
            -Times 1 `
            -Exactly
    }

    It 'does not install when the installed copy is exactly the minimum version' {

        # ARRANGE
        Mock Get-HighestInstalledModule {
            New-InstalledModuleStub -Version '1.0.0' }

        # ACT
        Invoke-ModuleInstall `
            -ModuleName 'Foo' `
            -MinimumVersion '1.0.0'

        # ASSERT
        Should -Invoke Install-GalleryModule `
            -Times 0
    }

    It 'does not install when any copy is installed and no minimum version is given' {

        # ARRANGE
        Mock Get-HighestInstalledModule {
            New-InstalledModuleStub -Version '0.1.0' }

        # ACT
        Invoke-ModuleInstall -ModuleName 'Foo'

        # ASSERT
        Should -Invoke Install-GalleryModule `
            -Times 0
    }

    It 'installs with no minimum version when none is given' {

        # ARRANGE

        # ACT
        Invoke-ModuleInstall -ModuleName 'Foo'

        # ASSERT
        Should -Invoke Install-GalleryModule `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $null -eq $MinimumVersion
            }
    }

    It 'loads the installed copy when no install is needed' {

        # ARRANGE
        Mock Get-HighestInstalledModule {
            New-InstalledModuleStub -Version '2.5.0' }

        $expectedVersion = [Version]'2.5.0'

        # ACT
        Invoke-ModuleInstall `
            -ModuleName 'Foo' `
            -MinimumVersion '1.0.0'

        # ASSERT
        Should -Invoke Import-ModuleIntoGlobalScope `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Name -eq 'Foo' `
                -and $Version -eq $expectedVersion
            }
    }

    It 'scans the module path once when no install is needed' {

        # ARRANGE
        Mock Get-HighestInstalledModule {
            New-InstalledModuleStub -Version '2.5.0' }

        # ACT
        Invoke-ModuleInstall `
            -ModuleName 'Foo' `
            -MinimumVersion '1.0.0'

        # ASSERT
        Should -Invoke Get-HighestInstalledModule `
            -Times 1 `
            -Exactly
    }

    It 'loads the copy the install added, not the outdated one' {

        # ARRANGE
        $script:scanCount = 0

        Mock Get-HighestInstalledModule {

            $script:scanCount++

            $script:scanCount -eq 1 `
                ? (New-InstalledModuleStub -Version '0.9.0') `
                : (New-InstalledModuleStub -Version '1.0.0')
        }

        $expectedVersion = [Version]'1.0.0'

        # ACT
        Invoke-ModuleInstall `
            -ModuleName 'Foo' `
            -MinimumVersion '1.0.0'

        # ASSERT
        Should -Invoke Import-ModuleIntoGlobalScope `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Version -eq $expectedVersion
            }
    }

    # Import-Module then reports the missing module in its own words.
    It 'still loads, with no version, when nothing is installed after the install' {

        # ARRANGE

        # ACT
        Invoke-ModuleInstall -ModuleName 'Foo'

        # ASSERT
        Should -Invoke Import-ModuleIntoGlobalScope `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $null -eq $Version
            }
    }

    It 'names the minimum version and the outdated copy in the install line' {

        # ARRANGE
        Mock Get-HighestInstalledModule {
            New-InstalledModuleStub -Version '0.9.0' }

        $expectedLine = 'Installing Foo >= 1.0.0 from PSGallery (installed: 0.9.0) ...'

        # ACT
        Invoke-ModuleInstall `
            -ModuleName 'Foo' `
            -MinimumVersion '1.0.0'

        # ASSERT
        Should -Invoke Write-Host `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Object -eq $expectedLine
            }
    }

    It 'names neither when it installs a missing module with no minimum version' {

        # ARRANGE
        $expectedLine = 'Installing Foo from PSGallery ...'

        # ACT
        Invoke-ModuleInstall -ModuleName 'Foo'

        # ASSERT
        Should -Invoke Write-Host `
            -Times 1 `
            -Exactly `
            -ParameterFilter {
                $Object -eq $expectedLine
            }
    }

    It 'logs nothing when no install is needed' {

        # ARRANGE
        Mock Get-HighestInstalledModule {
            New-InstalledModuleStub -Version '1.0.0' }

        # ACT
        Invoke-ModuleInstall -ModuleName 'Foo'

        # ASSERT
        Should -Invoke Write-Host `
            -Times 0
    }
}
