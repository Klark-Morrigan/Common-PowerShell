BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\Format-GitHubErrorAnnotation.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\Write-AnnotationLimitNotice.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Write-PesterFailureAnnotations.ps1"
    . "$PSScriptRoot\Fixtures\New-PesterFailureStub.ps1"
}

Describe 'Write-PesterFailureAnnotations' {

    BeforeEach {

        $Script:WrittenLines = [System.Collections.Generic.List[string]]::new()

        Mock Write-Host {
            $Script:WrittenLines.Add("$Object")
        }

        # Shows every argument, so each test sees what the annotation was made from.
        Mock Format-GitHubErrorAnnotation {
            "annotation|$File|$Line|$Title|$Message"
        }

        Mock Write-AnnotationLimitNotice {
            $Script:WrittenLines.Add("limit notice|$AnnotationCount")
        }
    }

    Context 'nothing failed' {

        It 'writes nothing' {

            Write-PesterFailureAnnotations -Failures @()

            $Script:WrittenLines | Should -HaveCount 0
        }
    }

    Context 'one failure' {

        It 'writes one annotation at its place, titled by its kind, with its name above its error' {

            Write-PesterFailureAnnotations -Failures (New-PesterFailureStub)

            $Script:WrittenLines[0] |
                Should -Be "annotation|D:\repo\Tests\Suite.Tests.ps1|7|Failed test|Suite.fails`nExpected 0, but got 1."
        }
    }

    Context 'the failure has no error message' {

        It 'writes its name alone' {

            Write-PesterFailureAnnotations -Failures (New-PesterFailureStub -Messages @())

            $Script:WrittenLines[0] |
                Should -Be 'annotation|D:\repo\Tests\Suite.Tests.ps1|7|Failed test|Suite.fails'
        }
    }

    Context 'several failures' {

        It 'writes one annotation each, in order, then the limit notice for their count' {

            $failures = @(
                New-PesterFailureStub -Name 'First.fails'
                New-PesterFailureStub `
                    -Kind 'setup or teardown' `
                    -Name 'Second'
            )

            Write-PesterFailureAnnotations -Failures $failures

            $Script:WrittenLines | Should -HaveCount 3
            $Script:WrittenLines[0] | Should -BeLike '*|Failed test|First.fails*'
            $Script:WrittenLines[1] | Should -BeLike '*|Failed setup or teardown|Second*'
            $Script:WrittenLines[2] | Should -Be 'limit notice|2'
        }
    }
}
