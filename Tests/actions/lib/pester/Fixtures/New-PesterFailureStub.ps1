# Builds one entry of the failure list Get-PesterFailures returns,
# for the suites of the functions that read that list.
#
function New-PesterFailureStub {
    param(
        [string] $Kind = 'test',
        [string] $Name = 'Suite.fails',
        [string] $File = 'D:\repo\Tests\Suite.Tests.ps1',
        [int] $Line = 7,
        [string[]] $Messages = @('Expected 0, but got 1.')
    )

    [PSCustomObject] @{
        Kind = $Kind
        Name = $Name
        File = $File
        Line = $Line
        Messages = $Messages
    }
}
