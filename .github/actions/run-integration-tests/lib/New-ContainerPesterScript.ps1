# Builds the script one container runs:
# load the functions the host mounted,
# run one test file through them,
# and end on an exit code that tells failed tests apart from a run that could not happen.
#
#   TestPath and ModuleTestsRoot are container paths.
#
#   ModuleTestsRoot, when given, tells the shared Module.Tests.ps1 where the module is.
#
#   HostRepoRoot is where the host keeps the repo.
#
#   A failure inside the container is at a container path, which names no file on the host;
#   with the host's root, the run reports each failure at the path the host knows it by.
#
#   The script holds no double quote:
#   it reaches the container as one command-line argument,
#   and a double quote inside an argument does not survive every shell on the way.
#
#   Depends on Get-ContainerRunContract being dot-sourced into the same scope.
#
function New-ContainerPesterScript {

    [OutputType([string])]
    param(
        [string] $TestPath,
        [string] $ModuleTestsRoot = '',
        [string] $HostRepoRoot = ''
    )

    $contract = Get-ContainerRunContract

    # A path goes into the script as a single-quoted string,
    # where a quote is written twice;
    # without that, a quote in a file name would end the string.
    $quoteLiteral = {
        param([string] $Text)

        "'$($Text.Replace("'", "''"))'"
    }

    $moduleTestsRootLine = $ModuleTestsRoot `
        ? "    `$env:MODULE_TESTS_ROOT = $(& $quoteLiteral $ModuleTestsRoot)" `
        : ''

    $modulesPath = & $quoteLiteral $contract.ModulesPath
    $annotationFormatter = & $quoteLiteral "$($contract.ActionsLibPath)/Format-GitHubErrorAnnotation.ps1"
    $pesterLibPath = & $quoteLiteral "$($contract.ActionsLibPath)/pester"
    $testPath = & $quoteLiteral $TestPath
    $containerRepoRoot = & $quoteLiteral $contract.RepoPath
    $hostRepoRoot = & $quoteLiteral $HostRepoRoot

    # The here-string expands the values above here, on the host.
    #
    # Variables prefixed with a backtick
    # are left for the container's PowerShell session to evaluate.
    #
    return @"
`$ErrorActionPreference = 'Stop'
try {
    `$env:PSModulePath = $modulesPath + [IO.Path]::PathSeparator + `$env:PSModulePath
    . $annotationFormatter
    foreach (`$pesterFunctionFile in Get-ChildItem -LiteralPath $pesterLibPath -Filter '*.ps1') {
        . `$pesterFunctionFile.FullName
    }
$moduleTestsRootLine
    `$failureCount = Invoke-PesterRun -Path $testPath -RunRoot $containerRepoRoot -ReportRoot $hostRepoRoot
}
catch {
    Write-Host ('The test run could not finish: ' + `$_.Exception.Message) -ForegroundColor Red
    exit $($contract.CouldNotRunExitCode)
}
if (`$failureCount -gt 0) { exit $($contract.TestsFailedExitCode) }
"@
}
