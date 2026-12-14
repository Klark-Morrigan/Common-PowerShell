# Runs one test file in a container of its own,
# and returns the exit code the container ended on.
#
#   A container per test file keeps one file's leftovers away from the next,
#   and all of them away from the host.
#
#   TestPath and ModuleTestsRoot are container paths.
#
#   Mounts maps each container path to the host path mounted there.
#
#   The repo's entry also tells the script where the host keeps the repo.
#
#   Depends on Get-ContainerRunContract and New-ContainerPesterScript
#   being dot-sourced into the same scope.
#
function Invoke-ContainerTestRun {

    [OutputType([int])]
    param(
        [string] $TestPath,
        [string] $DockerImage,
        [System.Collections.IDictionary] $Mounts,
        [string] $ModuleTestsRoot = ''
    )

    $containerRepoPath = (Get-ContainerRunContract).RepoPath
    $hostRepoRoot = $Mounts[$containerRepoPath]

    # Without it, every failure would be reported at a path that exists only in the container.
    if (-not $hostRepoRoot) {
        throw "The mounts hold no host path for $containerRepoPath, where the container sees the repo."
    }

    $containerScript = New-ContainerPesterScript `
        -TestPath $TestPath `
        -ModuleTestsRoot $ModuleTestsRoot `
        -HostRepoRoot $hostRepoRoot

    $volumeArguments = foreach ($containerPath in $Mounts.Keys) {
        '--volume'
        "$($Mounts[$containerPath]):$containerPath"
    }

    # --env with a bare name passes the host's value on when it has one;
    # on a GitHub runner, that makes the run inside annotate its failures.
    #
    # Out-Host keeps the container's output off this function's own output,
    # which is the exit code alone.
    #
    docker run `
        --rm `
        --env GITHUB_ACTIONS `
        @volumeArguments `
        $DockerImage `
        pwsh -Command $containerScript |
        Out-Host

    return $LASTEXITCODE
}
