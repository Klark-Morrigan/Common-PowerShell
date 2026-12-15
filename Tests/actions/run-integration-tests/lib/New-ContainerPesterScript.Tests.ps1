BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRunContract.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\New-ContainerPesterScript.ps1"

    # The tests read the generated script as PowerShell reads it, not as text:
    # how it is laid out is free to change, what it runs is not.

    # Parses a script and returns its syntax tree and its syntax error count.
    function ConvertTo-ParsedScript {
        param(
            [string] $ScriptText
        )

        $tokens = $null
        $parseErrors = $null

        $ast = [System.Management.Automation.Language.Parser]::ParseInput(
            $ScriptText,
            [ref] $tokens,
            [ref] $parseErrors)

        [PSCustomObject] @{
            Ast = $ast
            ErrorCount = $parseErrors.Count
        }
    }

    # Returns every node of the given type in the tree, in script order.
    function Find-AstNodes {
        param(
            [System.Management.Automation.Language.Ast] $Ast,
            [type] $NodeType
        )

        $Ast.FindAll(
            { param($node) $node -is $NodeType },
            $true)
    }

    # Returns the first call of a command, with its named arguments as values,
    # and where in the script it starts.
    function Find-CommandCall {
        param(
            [System.Management.Automation.Language.Ast] $Ast,
            [string] $CommandName
        )

        $call = Find-AstNodes `
                -Ast $Ast `
                -NodeType ([System.Management.Automation.Language.CommandAst]) |
            Where-Object { $_.GetCommandName() -eq $CommandName } |
            Select-Object -First 1

        if (-not $call) {
            return
        }

        $arguments = @{}
        $elements = $call.CommandElements

        for ($index = 1;
                $index -lt $elements.Count - 1;
                $index++) {

            if ($elements[$index] -is [System.Management.Automation.Language.CommandParameterAst]) {

                $arguments[$elements[$index].ParameterName] =
                    $elements[$index + 1].SafeGetValue()
            }
        }

        [PSCustomObject] @{
            StartOffset = $call.Extent.StartOffset
            Arguments = $arguments
        }
    }

    # Returns the first assignment to a variable, with the string values on its right side
    # in script order, and where in the script it starts.
    function Find-VariableAssignment {
        param(
            [System.Management.Automation.Language.Ast] $Ast,
            [string] $VariablePath
        )

        $assignment = Find-AstNodes `
                -Ast $Ast `
                -NodeType ([System.Management.Automation.Language.AssignmentStatementAst]) |
            Where-Object { $_.Left.VariablePath.UserPath -eq $VariablePath } |
            Select-Object -First 1

        if (-not $assignment) {
            return
        }

        [PSCustomObject] @{
            StartOffset = $assignment.Extent.StartOffset
            StringValues = @(
                Find-AstNodes `
                    -Ast $assignment.Right `
                    -NodeType ([System.Management.Automation.Language.StringConstantExpressionAst]) |
                    ForEach-Object Value
            )
        }
    }

    # Returns the exit code of every exit inside a node of the given type, such as a catch.
    function Find-ExitCodesWithin {
        param(
            [System.Management.Automation.Language.Ast] $Ast,
            [type] $EnclosingType
        )

        foreach ($enclosing in (Find-AstNodes `
                -Ast $Ast `
                -NodeType $EnclosingType)) {

            Find-AstNodes `
                -Ast $enclosing `
                -NodeType ([System.Management.Automation.Language.ExitStatementAst]) |
                ForEach-Object { $_.Pipeline.Extent.Text }
        }
    }
}

Describe 'New-ContainerPesterScript' {

    BeforeAll {

        $Script:Contract = Get-ContainerRunContract
    }

    Context 'a test file' {

        BeforeAll {

            $Script:ScriptText = New-ContainerPesterScript `
                -TestPath '/repo/Tests/Integration.DockerHost/Foo.Tests.ps1'

            $Script:Parsed = ConvertTo-ParsedScript -ScriptText $Script:ScriptText

            $Script:Run = Find-CommandCall `
                -Ast $Script:Parsed.Ast `
                -CommandName 'Invoke-PesterRun'
        }

        It 'is a script PowerShell can parse' {

            $Script:Parsed.ErrorCount | Should -Be 0
        }

        # The script reaches the container as one command-line argument,
        # and a double quote inside an argument does not survive every shell on the way.
        It 'holds no double quote' {

            $Script:ScriptText.
                Contains('"') |
                Should -BeFalse
        }

        It 'runs the test file through the shared run function' {

            $Script:Run.Arguments['Path'] |
                Should -Be '/repo/Tests/Integration.DockerHost/Foo.Tests.ps1'
        }

        It 'puts the modules the host mounted first, so the container downloads nothing' {

            $modulePathAssignment = Find-VariableAssignment `
                -Ast $Script:Parsed.Ast `
                -VariablePath 'env:PSModulePath'

            $modulePathAssignment.
                StringValues[0] |
                Should -Be $Script:Contract.ModulesPath

            $modulePathAssignment.
                StartOffset |
                Should -BeLessThan $Script:Run.StartOffset
        }

        It 'loads the shared functions from the lib mount before the run' {

            $loaderPath = "$($Script:Contract.ActionsLibPath)/Import-PesterRunnerFunctions.ps1"

            $loaderCall = Find-AstNodes `
                    -Ast $Script:Parsed.Ast `
                    -NodeType ([System.Management.Automation.Language.CommandAst]) |
                Where-Object {
                    $_.InvocationOperator -eq 'Dot' `
                        -and $_.CommandElements[0].SafeGetValue() -eq $loaderPath
                } |
                Select-Object -First 1

            $loaderCall |
                Should -Not -BeNullOrEmpty

            $loaderCall.
                Extent.
                StartOffset |
                Should -BeLessThan $Script:Run.StartOffset
        }

        It 'stops at the first error, so a failed load is not followed by a cascade' {

            $firstStatement = $Script:Parsed.Ast.EndBlock.Statements[0]

            $firstStatement.
                Left.
                VariablePath.
                UserPath |
                Should -Be 'ErrorActionPreference'

            $firstStatement.
                Right.
                Expression.
                Value |
                Should -Be 'Stop'
        }

        It 'ends on the tests-failed exit code when something failed' {

            $failureCheck = Find-AstNodes `
                    -Ast $Script:Parsed.Ast `
                    -NodeType ([System.Management.Automation.Language.IfStatementAst]) |
                Where-Object { $_.Clauses[0].Item1.Extent.Text -eq '$failureCount -gt 0' } |
                Select-Object -First 1

            Find-ExitCodesWithin `
                -Ast $failureCheck `
                -EnclosingType ([System.Management.Automation.Language.StatementBlockAst]) |
                Should -Be "$($Script:Contract.TestsFailedExitCode)"
        }

        It 'ends on the could-not-run exit code when the run itself broke' {

            Find-ExitCodesWithin `
                -Ast $Script:Parsed.Ast `
                -EnclosingType ([System.Management.Automation.Language.CatchClauseAst]) |
                Should -Be "$($Script:Contract.CouldNotRunExitCode)"
        }

        It 'says why the run broke' {

            $catch = Find-AstNodes `
                -Ast $Script:Parsed.Ast `
                -NodeType ([System.Management.Automation.Language.CatchClauseAst]) |
                Select-Object -First 1

            $catch.Extent.Text | Should -BeLike '*The test run could not finish: *'
        }

        It 'leaves MODULE_TESTS_ROOT alone' {

            Find-VariableAssignment `
                -Ast $Script:Parsed.Ast `
                -VariablePath 'env:MODULE_TESTS_ROOT' |
                Should -BeNullOrEmpty
        }
    }

    Context 'a host repo root' {

        BeforeAll {

            $Script:Parsed = ConvertTo-ParsedScript -ScriptText (
                New-ContainerPesterScript `
                    -TestPath '/repo/Tests/Integration.DockerHost/Foo.Tests.ps1' `
                    -HostRepoRoot "D:\a\It's\Repo")

            $Script:Run = Find-CommandCall `
                -Ast $Script:Parsed.Ast `
                -CommandName 'Invoke-PesterRun'
        }

        # A failure inside the container is at a container path,
        # which names no file for whoever reads the report on the host.
        It 'tells the run where the container and the host each see the repo' {

            $Script:Run.
                Arguments['RunRoot'] |
                Should -Be $Script:Contract.RepoPath

            $Script:Run.
                Arguments['ReportRoot'] |
                Should -Be "D:\a\It's\Repo"
        }

        It 'is still a script PowerShell can parse' {

            $Script:Parsed.ErrorCount | Should -Be 0
        }
    }

    Context 'a module tests root' {

        BeforeAll {

            $Script:Parsed = ConvertTo-ParsedScript -ScriptText (
                New-ContainerPesterScript `
                    -TestPath '/shared/ModuleExports.Tests.ps1' `
                    -ModuleTestsRoot '/repo/Common.PowerShell')

            $Script:Run = Find-CommandCall `
                -Ast $Script:Parsed.Ast `
                -CommandName 'Invoke-PesterRun'
        }

        It 'sets MODULE_TESTS_ROOT before the run' {

            $moduleRootAssignment = Find-VariableAssignment `
                -Ast $Script:Parsed.Ast `
                -VariablePath 'env:MODULE_TESTS_ROOT'

            $moduleRootAssignment.StringValues | Should -Be @('/repo/Common.PowerShell')
            $moduleRootAssignment.StartOffset | Should -BeLessThan $Script:Run.StartOffset
        }

        It 'is still a script PowerShell can parse' {

            $Script:Parsed.ErrorCount | Should -Be 0
        }
    }

    # The parsed values coming back whole is what shows each quote was doubled.
    Context 'a path with a single quote in it' {

        BeforeAll {

            $Script:Parsed = ConvertTo-ParsedScript -ScriptText (
                New-ContainerPesterScript `
                    -TestPath "/repo/Tests/Integration.DockerHost/It's.Tests.ps1" `
                    -ModuleTestsRoot "/repo/It's.Module")
        }

        It 'keeps the test path one whole string' {

            (Find-CommandCall `
                -Ast $Script:Parsed.Ast `
                -CommandName 'Invoke-PesterRun').Arguments['Path'] |
                Should -Be "/repo/Tests/Integration.DockerHost/It's.Tests.ps1"
        }

        It 'keeps the module root one whole string' {

            (Find-VariableAssignment `
                -Ast $Script:Parsed.Ast `
                -VariablePath 'env:MODULE_TESTS_ROOT').
                StringValues |
                Should -Be @("/repo/It's.Module")
        }

        It 'is still a script PowerShell can parse' {

            $Script:Parsed.ErrorCount | Should -Be 0
        }
    }
}
