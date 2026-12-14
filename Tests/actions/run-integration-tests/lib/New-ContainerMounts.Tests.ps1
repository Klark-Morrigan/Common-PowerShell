BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRunContract.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\New-ContainerMounts.ps1"
}

Describe 'New-ContainerMounts' {

    BeforeAll {

        $Script:Contract = Get-ContainerRunContract

        $Script:Mounts = New-ContainerMounts `
            -RepoRoot 'C:\repo' `
            -SharedTestsDir 'C:\common\.github\actions\run-integration-tests' `
            -ActionsLibDir 'C:\common\.github\actions\lib' `
            -Pester ([PSCustomObject] @{
                ModuleBase = 'C:\modules\Pester\9.8.7'
                Version = [version] '9.8.7' })
    }

    It 'mounts the repo where the container looks for it' {

        $Script:Mounts[$Script:Contract.RepoPath] |
            Should -Be 'C:\repo'
    }

    It 'mounts this action''s folder, which holds the shared test' {

        $Script:Mounts[$Script:Contract.SharedTestsPath] |
            Should -Be 'C:\common\.github\actions\run-integration-tests'
    }

    It 'mounts the shared functions' {

        $Script:Mounts[$Script:Contract.ActionsLibPath] |
            Should -Be 'C:\common\.github\actions\lib'
    }

    # Module name, then version: the folder layout PowerShell finds a module by.
    # Pester reads <word> in a test's name as a value to fill in, so the name says it in words.
    It 'mounts Pester under the modules path, in a folder named by its version under Pester' {

        $Script:Mounts["$($Script:Contract.ModulesPath)/Pester/9.8.7"] |
            Should -Be 'C:\modules\Pester\9.8.7'
    }

    It 'mounts nothing else' {

        $Script:Mounts.
            Count |
            Should -Be 4
    }
}
