BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-unit-tests\lib\Limit-TestLogRetention.ps1"
}

Describe 'Limit-TestLogRetention' {

    Context 'retention disabled (-MaxItems 0)' {

        It 'returns without warning or throwing' {

            Mock Write-Warning { }

            { Limit-TestLogRetention `
                -LogDirectory $TestDrive `
                -Filter '*.log' `
                -MaxItems 0 `
                -RetainedItemHelperPath 'C:\does\not\exist.ps1' } |
                Should -Not -Throw

            Should -Invoke Write-Warning `
                -Times 0 `
                -Exactly
        }
    }

    Context 'log directory not provided' {

        It 'returns without warning' {

            Mock Write-Warning { }

            Limit-TestLogRetention `
                -LogDirectory '' `
                -Filter '*.log' `
                -MaxItems 5 `
                -RetainedItemHelperPath 'C:\does\not\exist.ps1'

            Should -Invoke Write-Warning `
                -Times 0 `
                -Exactly
        }
    }

    Context 'retention helper is missing' {

        It 'warns and returns rather than throwing' {

            Mock Write-Warning { }

            { Limit-TestLogRetention `
                -LogDirectory $TestDrive `
                -Filter '*.log' `
                -MaxItems 5 `
                -RetainedItemHelperPath "$TestDrive\missing-helper.ps1" } |
                Should -Not -Throw

            Should -Invoke Write-Warning `
                -Times 1 `
                -Exactly
        }
    }
}
