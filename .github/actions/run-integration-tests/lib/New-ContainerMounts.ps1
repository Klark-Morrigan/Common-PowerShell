# Builds the mounts every test container gets:
# each container path, mapped to the host path mounted there.
#
#   Pester is mounted where the container looks for modules first,
#   so no container downloads it.
#
#   Pester takes the module info Install-RequiredPester returns.
#
#   Depends on Get-ContainerRunContract being dot-sourced into the same scope.
#
function New-ContainerMounts {

    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [string] $RepoRoot,
        [string] $SharedTestsDir,
        [string] $ActionsLibDir,
        [object] $Pester
    )

    $contract = Get-ContainerRunContract

    # Module name, then version: the folder layout PowerShell finds a module by.
    $pesterContainerPath = "$($contract.ModulesPath)/Pester/$($Pester.Version)"

    return [ordered]@{
        $contract.RepoPath = $RepoRoot
        $contract.SharedTestsPath = $SharedTestsDir
        $contract.ActionsLibPath = $ActionsLibDir
        $pesterContainerPath = $Pester.ModuleBase
    }
}
