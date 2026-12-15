BeforeAll {

    . "$PSScriptRoot\..\..\..\.github\actions\lib\Format-GitHubErrorAnnotation.ps1"
}

Describe 'Format-GitHubErrorAnnotation' {

    Context 'a message alone' {

        It 'writes an error command with no properties' {

            Format-GitHubErrorAnnotation `
                -Message 'something broke' |
                Should -Be '::error::something broke'
        }
    }

    Context 'a file and a line' {

        It 'names both before the message' {

            Format-GitHubErrorAnnotation `
                -Message 'bad line' `
                -File 'src/Code.ps1' `
                -Line 12 |
                Should -Be '::error file=src/Code.ps1,line=12::bad line'
        }
    }

    Context 'a file with no line' {

        It 'names the file alone' {

            Format-GitHubErrorAnnotation `
                -Message 'bad file' `
                -File 'src/Code.ps1' |
                Should -Be '::error file=src/Code.ps1::bad file'
        }
    }

    Context 'a title' {

        It 'names it after the place' {

            Format-GitHubErrorAnnotation `
                -Message 'bad line' `
                -File 'src/Code.ps1' `
                -Line 12 `
                -Title 'Failed test' |
                Should -Be '::error file=src/Code.ps1,line=12,title=Failed test::bad line'
        }
    }

    Context 'a message that spans lines' {

        It 'escapes the line breaks, so the whole message stays one command' {

            Format-GitHubErrorAnnotation `
                -Message "first`r`nsecond`nthird" |
                Should -Be '::error::first%0D%0Asecond%0Athird'
        }
    }

    Context 'a message with a percent sign' {

        It 'escapes it first, so it is not read as an escape' {

            Format-GitHubErrorAnnotation `
                -Message '100% of %0A' |
                Should -Be '::error::100%25 of %250A'
        }
    }

    Context 'a message with a colon and a comma' {

        It 'leaves both: only properties end at them' {

            Format-GitHubErrorAnnotation `
                -Message 'Expected: a, b' |
                Should -Be '::error::Expected: a, b'
        }
    }

    Context 'a property with a colon and a comma' {

        It 'escapes both, so the property does not end early' {

            Format-GitHubErrorAnnotation `
                -Message 'm' `
                -File 'C:\repo\a,b.ps1' `
                -Line 3 |
                Should -Be '::error file=C%3A\repo\a%2Cb.ps1,line=3::m'
        }
    }
}
