BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRunContract.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\New-ContainerMounts.ps1"

    $Script:Contract = Get-ContainerRunContract

    # Every case builds the mounts from the same host folders.
    function New-ContainerMountsForHost {

        New-ContainerMounts `
            -RepoRoot 'C:\repo' `
            -SharedTestsDir 'C:\common\.github\actions\run-integration-tests' `
            -ActionsLibDir 'C:\common\.github\actions\lib' `
            -CommonPowerShellDir 'C:\common\Common.PowerShell' `
            -Pester ([PSCustomObject] @{
                ModuleBase = 'C:\modules\Pester\9.8.7'
                Version = [version] '9.8.7' })
    }
}

Describe 'New-ContainerMounts' {

    It 'mounts the repo where the container looks for it' {

        # ARRANGE
        $expectedHostPath = 'C:\repo'

        # ACT
        $actualMounts = New-ContainerMountsForHost

        # ASSERT
        $actualMounts[$Script:Contract.RepoPath] |
            Should -Be $expectedHostPath
    }

    It "mounts this action's folder, which holds the shared test" {

        # ARRANGE
        $expectedHostPath = 'C:\common\.github\actions\run-integration-tests'

        # ACT
        $actualMounts = New-ContainerMountsForHost

        # ASSERT
        $actualMounts[$Script:Contract.SharedTestsPath] |
            Should -Be $expectedHostPath
    }

    It 'mounts the shared functions' {

        # ARRANGE
        $expectedHostPath = 'C:\common\.github\actions\lib'

        # ACT
        $actualMounts = New-ContainerMountsForHost

        # ASSERT
        $actualMounts[$Script:Contract.ActionsLibPath] |
            Should -Be $expectedHostPath
    }

    # The shared test installs the tested module's dependencies through its retry loop.
    It "mounts this action's Common.PowerShell sources" {

        # ARRANGE
        $expectedHostPath = 'C:\common\Common.PowerShell'

        # ACT
        $actualMounts = New-ContainerMountsForHost

        # ASSERT
        $actualMounts[$Script:Contract.CommonPowerShellPath] |
            Should -Be $expectedHostPath
    }

    # Module name, then version: the folder layout PowerShell finds a module by.
    #
    # Pester reads <word> in a test's name as a value to fill in, so the name says it in words.
    #
    It 'mounts Pester under the modules path, in a folder named by its version under Pester' {

        # ARRANGE
        $expectedHostPath = 'C:\modules\Pester\9.8.7'

        # ACT
        $actualMounts = New-ContainerMountsForHost

        # ASSERT
        $actualMounts["$($Script:Contract.ModulesPath)/Pester/9.8.7"] |
            Should -Be $expectedHostPath
    }

    It 'mounts nothing else' {

        # ARRANGE
        $expectedCount = 5

        # ACT
        $actualMounts = New-ContainerMountsForHost

        # ASSERT
        $actualMounts.Count | Should -Be $expectedCount
    }
}
