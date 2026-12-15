# Finds the installed copy of the required Pester version, or returns nothing.
#
#   Depends on Get-RequiredPesterVersion being dot-sourced into the same scope.
#
function Find-RequiredPester {

    [OutputType([System.Management.Automation.PSModuleInfo])]
    param()

    $requiredVersion = Get-RequiredPesterVersion

    return Get-Module `
            -ListAvailable `
            -Name Pester |
        Where-Object { $_.Version -eq $requiredVersion } |
        Select-Object -First 1
}
