BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRunContract.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\New-ContainerPesterScript.ps1"

    # Counts the syntax errors of a script, the way PowerShell itself would find them.
    function Get-ScriptParseErrorCount {
        param(
            [string] $ScriptText
        )

        $tokens = $null
        $parseErrors = $null

        $null = [System.Management.Automation.Language.Parser]::ParseInput(
            $ScriptText,
            [ref] $tokens,
            [ref] $parseErrors)

        $parseErrors.Count
    }
}

Describe 'New-ContainerPesterScript' {

    BeforeAll {

        $Script:Contract = Get-ContainerRunContract
    }

    Context 'a test file' {

        BeforeAll {

            $Script:ContainerScript = New-ContainerPesterScript `
                -TestPath '/repo/Tests/Integration.DockerHost/Foo.Tests.ps1'

            $Script:RunLine =
                '$failureCount = Invoke-PesterRun -Path ' +
                "'/repo/Tests/Integration.DockerHost/Foo.Tests.ps1'"
        }

        It 'is a script PowerShell can parse' {

            Get-ScriptParseErrorCount `
                -ScriptText $Script:ContainerScript |
                Should -Be 0
        }

        # The script reaches the container as one command-line argument,
        # and a double quote inside an argument does not survive every shell on the way.
        It 'holds no double quote' {

            $Script:ContainerScript.
                Contains('"') |
                Should -BeFalse
        }

        It 'runs the test file through the shared run function' {

            $Script:ContainerScript.
                Contains($Script:RunLine) |
                Should -BeTrue
        }

        It 'puts the modules the host mounted first, so the container downloads nothing' {

            $modulesLine =
                "`$env:PSModulePath = '$($Script:Contract.ModulesPath)' + [IO.Path]::PathSeparator"

            $Script:ContainerScript.
                IndexOf($modulesLine) |
                Should -BeGreaterThan -1

            $Script:ContainerScript.
                IndexOf($modulesLine) |
                Should -BeLessThan $Script:ContainerScript.IndexOf($Script:RunLine)
        }

        It 'loads the shared functions from the lib mount before the run' {

            $loadLine =
                "Get-ChildItem -LiteralPath '$($Script:Contract.ActionsLibPath)/pester' -Filter '*.ps1'"

            $Script:ContainerScript.
                IndexOf($loadLine) |
                Should -BeGreaterThan -1

            $Script:ContainerScript.
                IndexOf($loadLine) |
                Should -BeLessThan $Script:ContainerScript.IndexOf($Script:RunLine)
        }

        It 'stops at the first error, so a failed load is not followed by a cascade' {

            $Script:ContainerScript.
                StartsWith("`$ErrorActionPreference = 'Stop'") |
                Should -BeTrue
        }

        It 'ends on the tests-failed exit code when something failed' {

            $Script:ContainerScript.
                Contains("if (`$failureCount -gt 0) { exit $($Script:Contract.TestsFailedExitCode) }") |
                Should -BeTrue
        }

        It 'ends on the could-not-run exit code when the run itself broke' {

            $catchIndex = $Script:ContainerScript.
                IndexOf('catch {')

            $exitIndex = $Script:ContainerScript.
                IndexOf("exit $($Script:Contract.CouldNotRunExitCode)")

            $catchIndex |
                Should -BeGreaterThan $Script:ContainerScript.IndexOf($Script:RunLine)

            $exitIndex |
                Should -BeGreaterThan $catchIndex
        }

        It 'says why the run broke' {

            $Script:ContainerScript.
                Contains('The test run could not finish: ') |
                Should -BeTrue
        }

        It 'leaves MODULE_TESTS_ROOT alone' {

            $Script:ContainerScript.
                Contains('MODULE_TESTS_ROOT') |
                Should -BeFalse
        }
    }

    Context 'a host repo root' {

        BeforeAll {

            $Script:MappedScript = New-ContainerPesterScript `
                -TestPath '/repo/Tests/Integration.DockerHost/Foo.Tests.ps1' `
                -HostRepoRoot "D:\a\It's\Repo"
        }

        # A failure inside the container is at a container path,
        # which names no file for whoever reads the report on the host.
        It 'tells the run where the container and the host each see the repo' {

            $Script:MappedScript.
                Contains("-RunRoot '$($Script:Contract.RepoPath)' -ReportRoot 'D:\a\It''s\Repo'") |
                Should -BeTrue
        }

        It 'is still a script PowerShell can parse' {

            Get-ScriptParseErrorCount `
                -ScriptText $Script:MappedScript |
                Should -Be 0
        }
    }

    Context 'a module tests root' {

        It 'sets MODULE_TESTS_ROOT before the run' {

            $containerScript = New-ContainerPesterScript `
                -TestPath '/shared/Module.Tests.ps1' `
                -ModuleTestsRoot '/repo/Common.PowerShell'

            $moduleRootIndex = $containerScript.
                IndexOf("`$env:MODULE_TESTS_ROOT = '/repo/Common.PowerShell'")

            $runIndex = $containerScript.
                IndexOf('$failureCount = Invoke-PesterRun')

            $moduleRootIndex | Should -BeGreaterThan -1
            $moduleRootIndex | Should -BeLessThan $runIndex

            Get-ScriptParseErrorCount `
                -ScriptText $containerScript |
                Should -Be 0
        }
    }

    Context 'a path with a single quote in it' {

        BeforeAll {

            $Script:QuotedScript = New-ContainerPesterScript `
                -TestPath "/repo/Tests/Integration.DockerHost/It's.Tests.ps1" `
                -ModuleTestsRoot "/repo/It's.Module"
        }

        It 'doubles the quote, so the path stays one string' {

            $Script:QuotedScript.
                Contains("-Path '/repo/Tests/Integration.DockerHost/It''s.Tests.ps1'") |
                Should -BeTrue

            $Script:QuotedScript.
                Contains("`$env:MODULE_TESTS_ROOT = '/repo/It''s.Module'") |
                Should -BeTrue
        }

        It 'is still a script PowerShell can parse' {

            Get-ScriptParseErrorCount `
                -ScriptText $Script:QuotedScript |
                Should -Be 0
        }
    }
}
