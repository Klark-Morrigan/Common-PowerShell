BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Write-PesterFailureRecap.ps1"
    . "$PSScriptRoot\Fixtures\New-PesterFailureStub.ps1"
}

Describe 'Write-PesterFailureRecap' {

    BeforeEach {

        $Script:WrittenLines = [System.Collections.Generic.List[string]]::new()

        Mock Write-Host {
            $Script:WrittenLines.Add("$Object")
        }
    }

    Context 'nothing failed' {

        It 'writes nothing' {

            Write-PesterFailureRecap -Failures @()

            $Script:WrittenLines |
                Should -HaveCount 0
        }
    }

    Context 'one failure' {

        It 'writes a counted heading, the failure behind its marker and kind, its place and its error' {

            Write-PesterFailureRecap -Failures (New-PesterFailureStub)

            $Script:WrittenLines |
                Should -Be @(
                    ''
                    'Failures (1):'
                    '  [-] test: Suite.fails'
                    '      D:\repo\Tests\Suite.Tests.ps1:7'
                    '      Expected 0, but got 1.'
                )
        }
    }

    Context 'several failures' {

        It 'lists every one, in order, under one count' {

            $failures = @(
                New-PesterFailureStub `
                    -Name 'First.fails' `
                    -Line 3 `
                    -Messages 'first error'

                New-PesterFailureStub `
                    -Kind 'setup or teardown' `
                    -Name 'Second' `
                    -Line 9 `
                    -Messages 'second error'
            )

            Write-PesterFailureRecap -Failures $failures

            $Script:WrittenLines |
                Should -Be @(
                    ''
                    'Failures (2):'
                    '  [-] test: First.fails'
                    '      D:\repo\Tests\Suite.Tests.ps1:3'
                    '      first error'
                '  [-] setup or teardown: Second'
                '      D:\repo\Tests\Suite.Tests.ps1:9'
                '      second error'
                )
        }
    }

    Context 'the failure has no line' {

        It 'gives the file alone' {

            $failure = New-PesterFailureStub `
                -Kind 'test file that did not load' `
                -Name 'D:\repo\Tests\Broken.Tests.ps1' `
                -File 'D:\repo\Tests\Broken.Tests.ps1' `
                -Line 0 `
                -Messages 'Missing closing brace.'

            Write-PesterFailureRecap -Failures $failure

            $Script:WrittenLines |
                Should -Be @(
                    ''
                    'Failures (1):'
                    '  [-] test file that did not load: D:\repo\Tests\Broken.Tests.ps1'
                    '      D:\repo\Tests\Broken.Tests.ps1'
                    '      Missing closing brace.'
                )
        }
    }

    Context 'the failure has no place' {

        It 'writes no place line' {

            $failure = New-PesterFailureStub `
                -File '' `
                -Line 0

            Write-PesterFailureRecap -Failures $failure

            $Script:WrittenLines |
                Should -Be @(
                    ''
                    'Failures (1):'
                    '  [-] test: Suite.fails'
                    '      Expected 0, but got 1.'
                )
        }
    }

    Context 'the failure has no error message' {

        It 'writes its name and place alone' {

            Write-PesterFailureRecap `
                -Failures (New-PesterFailureStub `
                    -Messages @())

            $Script:WrittenLines |
                Should -Be @(
                    ''
                    'Failures (1):'
                    '  [-] test: Suite.fails'
                    '      D:\repo\Tests\Suite.Tests.ps1:7'
                )
        }
    }

    Context 'the error message is as long as the recap allows' {

        It 'writes every line of it' {

            $messages = 1..10 | ForEach-Object { "line $_" }

            Write-PesterFailureRecap `
                -Failures (New-PesterFailureStub `
                    -Messages $messages)

            $Script:WrittenLines |
                Should -Contain '      line 10'

            $Script:WrittenLines |
                Should -Not -Match 'more line'
        }
    }

    Context 'the error message is longer than the recap allows' {

        BeforeEach {

            $messages = 1..13 | ForEach-Object { "line $_" }

            Write-PesterFailureRecap `
                -Failures (New-PesterFailureStub `
                    -Messages $messages)
        }

        It 'writes the first lines' {

            $Script:WrittenLines |
                Should -Contain '      line 10'
        }

        It 'leaves the rest out' {

            $Script:WrittenLines |
                Should -Not -Contain '      line 11'
        }

        It 'says how many lines it left out, and where they are' {

            $Script:WrittenLines |
                Should -Contain '      ... 3 more line(s), shown where the failure happened'
        }
    }
}
