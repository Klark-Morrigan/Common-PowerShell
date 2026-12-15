# The one Pester version every test runner installs and loads.
#
#   Pinned to an exact version, not a range:
#   with a range, a new Pester release changes what the tests run on,
#   and which package a runner downloads and executes,
#   with no commit to review.
#
function Get-RequiredPesterVersion {

    [OutputType([version])]
    param()

    return [version] '5.7.1'
}
