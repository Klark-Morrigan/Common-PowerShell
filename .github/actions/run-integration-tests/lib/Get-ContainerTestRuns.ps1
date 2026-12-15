# Lists the container runs of an integration test run: one per test file,
# then the shared module exports test when the repo holds a module.
#
#   Each run carries its Name, the path of its test file in the container,
#   and the container path of the module, for the shared test alone.
#
#   A run is named by its path under the repo, which no two test files share:
#   the name heads the file's output and names it in the closing summary.
#
#   ModuleDirName is the repo's module folder; empty means no shared test runs.
#
#   Depends on Get-ContainerRelativePath and Get-ContainerRunContract
#   being dot-sourced into the same scope.
#
function Get-ContainerTestRuns {

    [OutputType([object[]])]
    param(
        [System.IO.FileInfo[]] $TestFiles = @(),
        [string] $ResolvedRoot,
        [string] $SharedTestFileName,
        [string] $ModuleDirName = ''
    )

    $contract = Get-ContainerRunContract

    $runs = @(
        foreach ($file in $TestFiles) {

            [PSCustomObject] @{

                Name = [IO.Path]::GetRelativePath(
                        $ResolvedRoot,
                        $file.FullName).
                    Replace('\', '/')

                TestPath = Get-ContainerRelativePath `
                    -ResolvedRoot $ResolvedRoot `
                    -File $file

                ModuleTestsRoot = ''
            }
        }

        if ($ModuleDirName) {

            [PSCustomObject] @{
                Name = "$SharedTestFileName (shared)"
                TestPath = "$($contract.SharedTestsPath)/$SharedTestFileName"
                ModuleTestsRoot = "$($contract.RepoPath)/$ModuleDirName"
            }
        }
    )

    # Always an array, through the comma-operator wrap:
    # a lone run would otherwise come back as one object,
    # which has no .Count under strict mode.
    return , $runs
}
