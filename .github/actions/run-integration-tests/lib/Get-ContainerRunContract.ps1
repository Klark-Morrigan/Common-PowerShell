# The agreement between the host, which starts one container per test file,
# and the script that container runs:
# where the host mounts what the script reads,
# and which exit code the script ends on.
#
#   Both sides read it here,
#   so neither can drift from the other.
#
function Get-ContainerRunContract {

    [OutputType([PSCustomObject])]
    param()

    return [PSCustomObject] @{

        # The repo under test.
        RepoPath = '/repo'

        # The folder of this action, which holds the shared ModuleExports.Tests.ps1.
        SharedTestsPath = '/shared'

        # The functions every action shares, among them how to run Pester.
        ActionsLibPath = '/actions-lib'

        # Modules the host has installed, so a container downloads nothing.
        ModulesPath = '/host-modules'

        # This action's own Common.PowerShell sources:
        # the retry loop the shared test installs the tested module's dependencies through.
        CommonPowerShellPath = '/common-powershell'

        # Not 1: PowerShell itself exits 1 on an error nothing caught,
        # which must not read as failed tests.
        TestsFailedExitCode = 3

        # The script could not start or finish the run.
        #
        # Any other non-zero exit code means the same,
        # coming from Docker or from PowerShell.
        #
        CouldNotRunExitCode = 4
    }
}
