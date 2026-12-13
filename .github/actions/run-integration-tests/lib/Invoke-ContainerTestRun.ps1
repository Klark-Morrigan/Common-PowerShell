# Runs one test file in a container of its own,
# and returns the exit code the container ended on.
#
#   A container per test file keeps one file's leftovers away from the next,
#   and all of them away from the host.
#
#   TestPath and ModuleTestsRoot are container paths.
#
#   Volumes lists the mounts as host:container pairs.
#
#   Depends on New-ContainerPesterScript being dot-sourced into the same scope.
#
function Invoke-ContainerTestRun {

    [OutputType([int])]
    param(
        [string] $TestPath,
        [string] $DockerImage,
        [string[]] $Volumes,
        [string] $ModuleTestsRoot = ''
    )

    $containerScript = New-ContainerPesterScript `
        -TestPath $TestPath `
        -ModuleTestsRoot $ModuleTestsRoot

    $volumeArguments = foreach ($volume in $Volumes) {
        '--volume'
        $volume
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
