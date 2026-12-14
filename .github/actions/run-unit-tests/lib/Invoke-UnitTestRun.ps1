# Runs the unit tests of one repo and returns how many things failed.
#
#   The unit tests are every *.Tests.ps1 under <TestsRoot>\Tests\ that needs no Docker,
#   plus the shared module registration test when the repo holds a module.
#
#   SharedModuleTestPath (the shared ModuleRegistration.Tests.ps1) is injected by the caller rather than derived here:
#   this file lives under lib\,
#   so its own $PSScriptRoot would point at the wrong directory.
#
#   Depends on Find-ModuleDirectory, Get-UnitTestFiles and Invoke-PesterRun
#   being dot-sourced into the same scope.
#
function Invoke-UnitTestRun {

    [OutputType([int])]
    param(
        [string] $TestsRoot,
        [string] $SharedModuleTestPath
    )

    $testsDir = [IO.Path]::Combine($TestsRoot, 'Tests')

    $testFilePaths = @(
        Get-UnitTestFiles `
            -TestsDir $testsDir |
            ForEach-Object { $_.FullName }
    )

    # The module is found by convention:
    # a direct subdirectory of TestsRoot whose name matches a .psd1 inside it
    # (e.g. Common.PowerShell\Common.PowerShell.psd1).
    $moduleDir = Find-ModuleDirectory -RootPath $TestsRoot

    if (-not $moduleDir) {

        Write-Host `
            "No module folder found under $TestsRoot - skipping the shared module registration test." `
            -ForegroundColor DarkGray
    }
    elseif (Test-Path -LiteralPath $SharedModuleTestPath) {

        # Lets the shared test find the module without knowing the repo's name.
        $env:MODULE_TESTS_ROOT = $moduleDir.FullName

        $testFilePaths += $SharedModuleTestPath
    }

    # Pester throws when given no path at all,
    # so an empty repo stops here.
    if ($testFilePaths.Count -eq 0) {

        Write-Host `
            'No unit test files found - nothing to run.' `
            -ForegroundColor Yellow

        return 0
    }

    # The files go to Pester one by one;
    # given the Tests\ folder, it would find the Docker suites again.
    return Invoke-PesterRun `
        -Path $testFilePaths `
        -TestResultPath ([IO.Path]::Combine($TestsRoot, 'TestResults.xml'))
}
