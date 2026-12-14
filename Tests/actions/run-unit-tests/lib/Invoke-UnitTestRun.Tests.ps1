BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\Find-ModuleDirectory.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Invoke-PesterRun.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-unit-tests\lib\Get-UnitTestFiles.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-unit-tests\lib\Invoke-UnitTestRun.ps1"

    $Script:ModuleTestsRootVariable = 'MODULE_TESTS_ROOT'
}

Describe 'Invoke-UnitTestRun' {

    BeforeEach {

        $Script:ModuleTestsRootBefore = [Environment]::GetEnvironmentVariable(
            $Script:ModuleTestsRootVariable)

        [Environment]::SetEnvironmentVariable(
            $Script:ModuleTestsRootVariable,
            $null)

        # The shared module test exists on disk,
        # so only the module folder decides whether it runs.
        $Script:SharedModuleTest = Join-Path $TestDrive 'ModuleRegistration.Tests.ps1'

        Set-Content `
            -LiteralPath $Script:SharedModuleTest `
            -Value '# shared module test'

        Mock Get-UnitTestFiles {
            [System.IO.FileInfo] 'D:\repo\Tests\A.Tests.ps1'
            [System.IO.FileInfo] 'D:\repo\Tests\B.Tests.ps1'
        }

        Mock Find-ModuleDirectory { }

        Mock Invoke-PesterRun {
            0 }

        Mock Write-Host { }
    }

    AfterEach {

        [Environment]::SetEnvironmentVariable(
            $Script:ModuleTestsRootVariable,
            $Script:ModuleTestsRootBefore)
    }

    Context 'the repo holds unit tests and no module' {

        It 'looks for test files in the Tests folder of the repo' {

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest

            Should -Invoke Get-UnitTestFiles `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $TestsDir -eq 'D:\repo\Tests'
                }
        }

        It 'runs exactly the files it found' {

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest

            Should -Invoke Invoke-PesterRun `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    ($Path -join '|') -eq 'D:\repo\Tests\A.Tests.ps1|D:\repo\Tests\B.Tests.ps1'
                }
        }

        It 'asks for the result file at the root of the repo' {

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest

            Should -Invoke Invoke-PesterRun `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $TestResultPath -eq 'D:\repo\TestResults.xml'
                }
        }

        It 'says that the shared module test is skipped' {

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest

            Should -Invoke Write-Host `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Object -like '*No module folder*D:\repo*'
                }
        }

        It 'leaves MODULE_TESTS_ROOT alone' {

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest

            [Environment]::GetEnvironmentVariable($Script:ModuleTestsRootVariable) |
                Should -BeNullOrEmpty
        }
    }

    Context 'the repo holds a module' {

        BeforeEach {

            Mock Find-ModuleDirectory {
                [System.IO.DirectoryInfo] 'D:\repo\My.Module' }
        }

        It 'runs the shared module test after the files it found' {

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest

            $expectedPaths = @(
                'D:\repo\Tests\A.Tests.ps1'
                'D:\repo\Tests\B.Tests.ps1'
                $Script:SharedModuleTest
            ) -join '|'

            Should -Invoke Invoke-PesterRun `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    ($Path -join '|') -eq $expectedPaths
                }
        }

        It 'tells the shared module test where the module is' {

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest

            [Environment]::GetEnvironmentVariable($Script:ModuleTestsRootVariable) |
                Should -Be 'D:\repo\My.Module'
        }

        It 'says nothing about a skipped shared module test' {

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest

            Should -Invoke Write-Host `
                -Times 0 `
                -Exactly
        }
    }

    Context 'the repo holds a module and no unit test' {

        It 'still runs the shared module test' {

            Mock Get-UnitTestFiles { }

            Mock Find-ModuleDirectory {
                [System.IO.DirectoryInfo] 'D:\repo\My.Module' }

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest

            Should -Invoke Invoke-PesterRun `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    ($Path -join '|') -eq $Script:SharedModuleTest
                }
        }
    }

    Context 'the repo holds no test file at all' {

        BeforeEach {

            Mock Get-UnitTestFiles { }
        }

        It 'returns zero without starting Pester' {

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest |
                Should -Be 0

            Should -Invoke Invoke-PesterRun `
                -Times 0 `
                -Exactly
        }

        It 'says that there is nothing to run' {

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest

            Should -Invoke Write-Host `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Object -like 'No unit test files found*'
                }
        }
    }

    Context 'the run failed' {

        It 'returns how many things failed' {

            Mock Invoke-PesterRun {
                3 }

            Invoke-UnitTestRun `
                -TestsRoot 'D:\repo' `
                -SharedModuleTestPath $Script:SharedModuleTest |
                Should -Be 3
        }
    }
}
