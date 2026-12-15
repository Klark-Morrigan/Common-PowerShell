BeforeAll {

    . "$PSScriptRoot\..\..\..\.github\actions\lib\Format-GitHubErrorAnnotation.ps1"
    . "$PSScriptRoot\..\..\..\.github\actions\lib\Write-AnnotationLimitNotice.ps1"
    . "$PSScriptRoot\..\..\..\.github\actions\lib\Write-LintReport.ps1"

    # The message leaves the path out, so only the report itself can name it.
    $script:DescribeHit = { param($hit) "problem on line $($hit.LineNumber)" }
}

Describe 'Write-LintReport' {

    # Ignore, not SilentlyContinue, is what keeps Write-Host lines out of the suite's output;
    # InformationVariable still captures them either way.
    BeforeEach {

        # Writes through Write-Host, so its line lands in the captured information records too.
        Mock Write-AnnotationLimitNotice {
            Write-Host "limit notice|$AnnotationCount"
        }
    }

    It 'prints the pass line and returns 0 when there are no hits' {

        $exitCode = Write-LintReport `
            -Hits @() `
            -PassMessage 'nothing found.' `
            -DescribeHit $script:DescribeHit `
            -FindingLabel 'finding(s)' `
            -InformationVariable printed `
            -InformationAction Ignore

        $exitCode |
            Should -Be 0

        @($printed |
            ForEach-Object { "$_" }) |
            Should -Be @('Lint OK: nothing found.')
    }

    # GitHub's log view keeps only an annotation's message,
    # so the plain line under it is what names the file and line there.
    It 'prints an annotation and its location per hit, the limit notice, then the failure count, and returns 1' {

        # Shows every argument, so the test sees what each annotation was made from.
        Mock Format-GitHubErrorAnnotation {
            "annotation|$File|$Line|$Message" }

        $hits = @(
            [PSCustomObject] @{
                Path = 'C:\repo\A.ps1'
                LineNumber = 3 }
            [PSCustomObject] @{
                Path = 'C:\repo\B.ps1'
                LineNumber = 7 })

        $exitCode = Write-LintReport `
            -Hits $hits `
            -PassMessage 'nothing found.' `
            -DescribeHit $script:DescribeHit `
            -FindingLabel 'finding(s)' `
            -InformationVariable printed `
            -InformationAction Ignore

        $exitCode |
            Should -Be 1

        @($printed |
            ForEach-Object { "$_" }) |
            Should -Be @(
                'annotation|C:\repo\A.ps1|3|problem on line 3'
                '  C:\repo\A.ps1:3'
                'annotation|C:\repo\B.ps1|7|problem on line 7'
                '  C:\repo\B.ps1:7'
                'limit notice|2'
                'Lint FAILED: 2 finding(s) found.'
            )
    }
}
