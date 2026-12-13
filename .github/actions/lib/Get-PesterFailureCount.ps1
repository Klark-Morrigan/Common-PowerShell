# Counts everything that failed in a Pester run: tests, setup or teardown
# blocks, and test files that did not load.
#
#   Pester's FailedCount holds failed tests alone.
#
#   A test file that throws or does not parse runs no test,
#   and a throwing AfterAll fails no test, so a
#   run judged on FailedCount passes with either.
#
#   A run that found no test is not a failed one: a test file that loads and
#   holds no test adds nothing here.
#
#   Only Pester's own failure lists count.
#
#   Result takes the object Invoke-Pester returns when Run.PassThru is set.
#
function Get-PesterFailureCount {

    [OutputType([int])]
    param(
        [object] $Result
    )

    return $Result.FailedCount `
        + $Result.FailedBlocksCount `
        + $Result.FailedContainersCount
}
