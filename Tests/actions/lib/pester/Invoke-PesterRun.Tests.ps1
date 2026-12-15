BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\Format-GitHubErrorAnnotation.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\Write-AnnotationLimitNotice.ps1"

    $pesterLib = "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester"
    . "$pesterLib\ConvertTo-ReportPath.ps1"
    . "$pesterLib\Find-RequiredPester.ps1"
    . "$pesterLib\Get-PesterFailureLocation.ps1"
    . "$pesterLib\Get-PesterFailures.ps1"
    . "$pesterLib\Get-RequiredPesterVersion.ps1"
    . "$pesterLib\Install-RequiredPester.ps1"
    . "$pesterLib\Invoke-PesterRun.ps1"
    . "$pesterLib\Write-PesterFailureAnnotations.ps1"
    . "$pesterLib\Write-PesterFailureRecap.ps1"

    . "$PSScriptRoot\Fixtures\New-PesterFailureStub.ps1"

    $Script:GitHubActionsVariable = 'GITHUB_ACTIONS'
}

Describe 'Invoke-PesterRun' {

    BeforeEach {

        $Script:GitHubActionsBefore = [Environment]::GetEnvironmentVariable(
            $Script:GitHubActionsVariable)

        [Environment]::SetEnvironmentVariable(
            $Script:GitHubActionsVariable,
            $null)

        $Script:Failures = @()
        $Script:RunResult = [PSCustomObject] @{ TotalCount = 5 }
        $Script:Calls = [System.Collections.Generic.List[string]]::new()

        Mock Install-RequiredPester {
            $Script:Calls.Add('install')
            [PSCustomObject] @{ Path = 'D:\modules\Pester\9.8.7\Pester.psd1' }
        }

        Mock Import-Module {
            $Script:Calls.Add('import') }

        Mock Invoke-Pester {

            $Script:Calls.Add('run')
            $Script:Configuration = $Configuration
            $Script:RunResult
        }

        Mock Get-PesterFailures {
            , $Script:Failures }

        Mock Write-PesterFailureAnnotations {
            $Script:Calls.Add('annotations') }

        Mock Write-PesterFailureRecap {
            $Script:Calls.Add('recap') }

        Mock Write-Host { }
    }

    AfterEach {

        [Environment]::SetEnvironmentVariable(
            $Script:GitHubActionsVariable,
            $Script:GitHubActionsBefore)
    }

    Context 'loading Pester' {

        # By its path, so no other installed copy can be the one that loads.
        It 'installs the required version, then loads the very copy it installed, before the run' {

            Invoke-PesterRun -Path 'D:\repo\Tests'

            $Script:Calls[0..2] | Should -Be @(
                'install',
                'import',
                'run')

            Should -Invoke Import-Module `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Name -eq 'D:\modules\Pester\9.8.7\Pester.psd1'
                }
        }
    }

    Context 'configuring the run' {

        It 'runs the given paths' {

            Invoke-PesterRun -Path 'D:\repo\Tests\A.Tests.ps1', 'D:\repo\Tests\B.Tests.ps1'

            $Script:Configuration.
                Run.
                Path.
                Value |
                Should -Be @(
                    'D:\repo\Tests\A.Tests.ps1',
                    'D:\repo\Tests\B.Tests.ps1'
                )
        }

        It 'asks Pester for its result and its detailed output' {

            Invoke-PesterRun -Path 'D:\repo\Tests'

            $Script:Configuration.
                Run.
                PassThru.
                Value |
                Should -BeTrue

            $Script:Configuration.
                Output.
                Verbosity.
                Value |
                Should -Be 'Detailed'
        }

        It 'turns off the annotations Pester writes itself, which carry no file or line' {

            Invoke-PesterRun -Path 'D:\repo\Tests'

            $Script:Configuration.
                Output.
                CIFormat.
                Value |
                Should -Be 'None'
        }

        It 'writes no result file unless asked' {

            Invoke-PesterRun -Path 'D:\repo\Tests'

            $Script:Configuration.
                TestResult.
                Enabled.
                Value |
                Should -BeFalse
        }

        It 'writes the result file it is asked for' {

            Invoke-PesterRun `
                -Path 'D:\repo\Tests' `
                -TestResultPath 'D:\repo\TestResults.xml'

            $Script:Configuration.
                TestResult.
                Enabled.
                Value |
                Should -BeTrue

            $Script:Configuration.
                TestResult.
                OutputPath.
                Value |
                Should -Be 'D:\repo\TestResults.xml'
        }
    }

    Context 'nothing failed' {

        It 'returns zero' {

            Invoke-PesterRun `
                -Path 'D:\repo\Tests' |
                Should -Be 0
        }

        It 'says nothing about an empty run' {

            Invoke-PesterRun -Path 'D:\repo\Tests'

            Should -Invoke Write-Host `
                -Times 0 `
                -Exactly
        }
    }

    Context 'something failed' {

        BeforeEach {

            $Script:Failures = @(
                New-PesterFailureStub -Name 'First.fails'

                New-PesterFailureStub `
                    -Kind 'test file that did not load' `
                    -Name 'Broken.Tests.ps1'
            )
        }

        It 'returns how many things failed' {

            Invoke-PesterRun `
                -Path 'D:\repo\Tests' |
                Should -Be 2
        }

        It 'reads the failures from the result Pester returned' {

            Invoke-PesterRun -Path 'D:\repo\Tests'

            Should -Invoke Get-PesterFailures `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Result.TotalCount -eq 5
                }
        }

        It 'asks for no path conversion when the run sees the repo where the reader does' {

            Invoke-PesterRun -Path 'D:\repo\Tests'

            Should -Invoke Get-PesterFailures `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $RunRoot -eq '' -and $ReportRoot -eq ''
                }
        }

        It 'passes on where the run and the reader each see the repo' {

            Invoke-PesterRun `
                -Path '/repo/Tests' `
                -RunRoot '/repo' `
                -ReportRoot '/work/Repo'

            Should -Invoke Get-PesterFailures `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $RunRoot -eq '/repo' -and $ReportRoot -eq '/work/Repo'
                }
        }

        It 'lists them after the run' {

            Invoke-PesterRun -Path 'D:\repo\Tests'

            $Script:Calls | Should -Be @(
                'install',
                'import',
                'run',
                'recap'
            )

            Should -Invoke Write-PesterFailureRecap `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Failures.Count -eq 2 `
                        -and $Failures[0].Name -eq 'First.fails'
                }
        }
    }

    Context 'no test ran and nothing failed' {

        It 'says so, since a run with no test looks like a passing one' {

            $Script:RunResult = [PSCustomObject] @{
                TotalCount = 0 }

            Invoke-PesterRun -Path 'D:\repo\Tests'

            Should -Invoke Write-Host `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Object -like 'No tests ran*'
                }
        }
    }

    Context 'no test ran because a test file did not load' {

        It 'leaves the empty-run notice out: the failure already explains it' {

            $Script:RunResult = [PSCustomObject] @{ TotalCount = 0 }
            $Script:Failures = @(New-PesterFailureStub -Kind 'test file that did not load')

            Invoke-PesterRun `
                -Path 'D:\repo\Tests' |
                Should -Be 1

            Should -Invoke Write-Host `
                -Times 0 `
                -Exactly
        }
    }

    Context 'outside GitHub Actions' {

        It 'writes no annotations' {

            $Script:Failures = @(New-PesterFailureStub)

            Invoke-PesterRun -Path 'D:\repo\Tests'

            Should -Invoke Write-PesterFailureAnnotations `
                -Times 0 `
                -Exactly
        }
    }

    Context 'inside GitHub Actions' {

        It 'writes the annotations ahead of the recap, so the recap still closes the log' {

            [Environment]::SetEnvironmentVariable(
                $Script:GitHubActionsVariable,
                'true')

            $Script:Failures = @(New-PesterFailureStub)

            Invoke-PesterRun -Path 'D:\repo\Tests'

            $Script:Calls | Should -Be @(
                'install',
                'import',
                'run',
                'annotations',
                'recap'
            )
        }
    }
}
