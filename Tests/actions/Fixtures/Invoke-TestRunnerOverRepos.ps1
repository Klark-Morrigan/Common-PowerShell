# Runs a test runner script over small throwaway repos,
# one child PowerShell each, all at once, and returns what each run printed and how it exited.
#
#   A runner cannot be called from inside a suite: it starts Pester,
#   and Pester refuses to start a run inside its own run.
#
#   A child process has no such run.
#
#   Repos maps a repo name to the text of its one test file,
#   or to $null for a repo with no test folder at all.
#
#   Each repo is written under WorkRoot, with its test file in TestsSubfolder.
#
#   ExtraArgumentsByRepo maps a repo name to further arguments for its run.
#
#   Environment maps variable names to the values every child sees, $null to unset one.
#   Environment variables belong to the whole process, so they are set around all the
#   children at once and put back afterwards; a run that needs other values is a call of its own.
#
#   Returns a hashtable of repo name to an object with ExitCode and Output.
#
function Invoke-TestRunnerOverRepos {
    param(
        [string] $RunnerPath,
        [System.Collections.IDictionary] $Repos,
        [string] $TestsSubfolder,
        [string] $WorkRoot,
        [hashtable] $ExtraArgumentsByRepo = @{},
        [hashtable] $Environment = @{}
    )

    $testFileName = 'Sample.Tests.ps1'

    # Above the default limit of five, so every repo's child starts at once.
    $everyRepoAtOnce = [Math]::Max($Repos.Count, 1)

    $runs = foreach ($name in $Repos.Keys) {

        $root = Join-Path $WorkRoot $name

        New-Item `
            -ItemType Directory `
            -Path $root `
            -Force |
            Out-Null

        if ($null -ne $Repos[$name]) {

            $testsDir = Join-Path $root $TestsSubfolder

            New-Item `
                -ItemType Directory `
                -Path $testsDir `
                -Force |
                Out-Null

            Set-Content `
                -LiteralPath (Join-Path $testsDir $testFileName) `
                -Value $Repos[$name]
        }

        [PSCustomObject] @{
            Name = $name
            Root = $root
            ExtraArguments = @($ExtraArgumentsByRepo[$name])
        }
    }

    $results = @{}

    $valuesBefore = @{}
    foreach ($variableName in $Environment.Keys) {

        $valuesBefore[$variableName] = `
            [Environment]::GetEnvironmentVariable($variableName)

        [Environment]::SetEnvironmentVariable(
            $variableName,
            $Environment[$variableName])
    }

    try {
        $runs |
            ForEach-Object `
                -ThrottleLimit $everyRepoAtOnce `
                -Parallel {

                    $extraArguments = @($_.
                        ExtraArguments |
                        Where-Object { $_ })

                    # NonInteractive: a runner asking for input would otherwise wait forever.
                    $output = & pwsh `
                        -NoProfile `
                        -NonInteractive `
                        -File $using:RunnerPath `
                        -TestsRoot $_.Root `
                        @extraArguments `
                        *>&1

                    [PSCustomObject] @{
                        Name = $_.Name
                        ExitCode = $LASTEXITCODE
                        Output = ($output | Out-String)
                    }
                } |
            ForEach-Object { $results[$_.Name] = $_ }
    }
    finally {
        foreach ($variableName in $valuesBefore.Keys) {

            [Environment]::SetEnvironmentVariable(
                $variableName,
                $valuesBefore[$variableName])
        }
    }

    return $results
}
