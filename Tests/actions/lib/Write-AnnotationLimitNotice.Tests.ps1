BeforeAll {

    . "$PSScriptRoot\..\..\..\.github\actions\lib\Write-AnnotationLimitNotice.ps1"
}

Describe 'Write-AnnotationLimitNotice' {

    BeforeEach {

        $Script:WrittenLines = [System.Collections.Generic.List[string]]::new()

        Mock Write-Host {
            $Script:WrittenLines.Add("$Object")
        }
    }

    Context 'no more annotations than GitHub shows' {

        It 'says nothing for <_> annotation(s)' -ForEach 0, 1, 10 {

            Write-AnnotationLimitNotice -AnnotationCount $_

            $Script:WrittenLines | Should -HaveCount 0
        }
    }

    Context 'more annotations than GitHub shows' {

        It 'says how many will not show, and where they are instead' {

            Write-AnnotationLimitNotice -AnnotationCount 13

            $Script:WrittenLines | Should -Be @(
                'GitHub shows the first 10 error annotations of a step: the other 3 are in this log alone.')
        }
    }
}
