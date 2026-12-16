BeforeAll {

    # Which modules a caller can see depends on the module boundary:
    # Invoke-ModuleInstall runs inside Common.PowerShell, the caller outside it.
    #
    # A dot-sourced copy has no boundary, so the module itself is loaded here.
    #
    Import-Module `
        ([IO.Path]::Combine($PSScriptRoot, '..', '..', 'Common.PowerShell', 'Common.PowerShell.psd1')) `
        -Force

    # Every module these cases load is installed on a module path of their own, so no case reaches the gallery.
    $script:modulesRoot = [IO.Path]::Combine($TestDrive, 'Modules')
    $script:originalModulePath = $env:PSModulePath

    $env:PSModulePath = $script:modulesRoot `
        + [IO.Path]::PathSeparator `
        + $env:PSModulePath

    function New-TestModule {
        param(
            [string] $Name,
            [Version] $Version,
            [object[]] $RequiredModules = @(),
            [string] $Body = ''
        )

        $moduleFolder = [IO.Path]::Combine(
            $script:modulesRoot,
            $Name,
            "$Version")

        New-Item `
            -ItemType Directory `
            -Path $moduleFolder `
            -Force |
            Out-Null

        Set-Content `
            -Path ([IO.Path]::Combine($moduleFolder, "$Name.psm1")) `
            -Value $Body

        New-ModuleManifest `
            -Path ([IO.Path]::Combine($moduleFolder, "$Name.psd1")) `
            -RootModule "$Name.psm1" `
            -ModuleVersion $Version `
            -RequiredModules $RequiredModules `
            -FunctionsToExport '*'
    }
}

AfterAll {

    $env:PSModulePath = $script:originalModulePath

    Remove-Module Common.PowerShell `
        -Force `
        -ErrorAction SilentlyContinue
}

Describe 'Invoke-ModuleInstall' {

    BeforeEach {

        # The unload line would read like a real run in the suite's output.
        Mock Write-Host {} -ModuleName Common.PowerShell
    }

    AfterEach {

        Get-Module `
            -Name 'IntegrationTest*' `
            -All |
            Remove-Module -Force

        Remove-Item `
            -Path $script:modulesRoot `
            -Recurse `
            -Force `
            -ErrorAction SilentlyContinue
    }

    # Importing the dependent module loads its dependency only where the import ran:
    # inside Common.PowerShell, out of the caller's sight.
    It 'makes a module that another module requires visible to the caller' {

        # ARRANGE
        New-TestModule `
            -Name 'IntegrationTestDependency' `
            -Version '1.0.0'

        New-TestModule `
            -Name 'IntegrationTestDependent' `
            -Version '1.0.0' `
            -RequiredModules @(@{
                ModuleName = 'IntegrationTestDependency'
                ModuleVersion = '1.0.0' })

        Common.PowerShell\Invoke-ModuleInstall -ModuleName 'IntegrationTestDependent'

        $expectedVersions = @([Version]'1.0.0')

        # ACT
        Common.PowerShell\Invoke-ModuleInstall -ModuleName 'IntegrationTestDependency'

        # ASSERT
        @(Get-Module `
            -Name 'IntegrationTestDependency').
            Version |
            Should -Be $expectedVersions
    }

    It 'unloads an older copy the caller loaded' {

        # ARRANGE
        New-TestModule `
            -Name 'IntegrationTestVersioned' `
            -Version '1.0.0'

        New-TestModule `
            -Name 'IntegrationTestVersioned' `
            -Version '2.0.0'

        Import-Module `
            -Name 'IntegrationTestVersioned' `
            -RequiredVersion '1.0.0' `
            -Global

        $expectedVersions = @([Version]'2.0.0')

        # ACT
        Common.PowerShell\Invoke-ModuleInstall -ModuleName 'IntegrationTestVersioned'

        # ASSERT
        @(Get-Module `
            -Name 'IntegrationTestVersioned' `
            -All).
            Version |
            Should -Be $expectedVersions
    }

    It 'reuses a copy the caller loaded rather than running it again' {

        # ARRANGE

        # The module adds a line to this log each time it runs.
        $loadLog = [IO.Path]::Combine($TestDrive, 'loads.log')

        New-TestModule `
            -Name 'IntegrationTestLoadCounter' `
            -Version '1.0.0' `
            -Body "Add-Content -LiteralPath '$loadLog' -Value 'loaded'"

        Import-Module `
            -Name 'IntegrationTestLoadCounter' `
            -Global

        $expectedLoadCount = 1

        # ACT
        Common.PowerShell\Invoke-ModuleInstall -ModuleName 'IntegrationTestLoadCounter'

        # ASSERT
        @(Get-Content `
            -LiteralPath $loadLog).
            Count |
            Should -Be $expectedLoadCount
    }
}
