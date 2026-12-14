BeforeAll {

    . "$PSScriptRoot\..\..\..\.github\actions\assert-changelog-version\Assert-ChangelogVersion.ps1"
}

Describe 'Assert-ChangelogVersion' {

    # No test reads the progress lines; printed, they read like a real run in the suite's output.
    BeforeEach {
        Mock Write-Host {}
    }

    Context 'when the manifest and changelog versions match' {

        BeforeEach {

            Mock Import-PowerShellDataFile { @{
                ModuleVersion = '8.1.0' } }

            Mock Get-LatestChangelogVersion {
                '8.1.0' }
        }

        It 'does not throw' {

            { Assert-ChangelogVersion `
                -Psd1 'm.psd1' `
                -Changelog 'CHANGELOG.md' } |
                Should -Not -Throw
        }

        It 'reads the manifest from the provided psd1 path' {

            Assert-ChangelogVersion `
                -Psd1 'sub\m.psd1' |
                Out-Null

            Should -Invoke Import-PowerShellDataFile `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Path -eq 'sub\m.psd1'
                }
        }

        It 'reads the provided changelog path' {

            Assert-ChangelogVersion `
                -Psd1 'm.psd1' `
                -Changelog 'sub\CHANGELOG.md' |
                Out-Null

            Should -Invoke Get-LatestChangelogVersion `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Changelog -eq 'sub\CHANGELOG.md'
                }
        }

        It 'defaults the changelog to CHANGELOG.md' {

            Assert-ChangelogVersion `
                -Psd1 'm.psd1' |
                Out-Null

            Should -Invoke Get-LatestChangelogVersion `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Changelog -eq 'CHANGELOG.md'
                }
        }
    }

    Context 'when the versions diverge' {

        It 'throws naming both versions' {

            Mock Import-PowerShellDataFile { @{
                ModuleVersion = '8.2.0' } }

            Mock Get-LatestChangelogVersion {
                '8.1.0' }

            { Assert-ChangelogVersion `
                -Psd1 'm.psd1' } |
                Should -Throw '*ModuleVersion ''8.2.0''*does not match*''8.1.0''*'
        }
    }

    Context 'when the changelog has no version section' {

        It 'throws' {

            Mock Import-PowerShellDataFile { @{
                ModuleVersion = '8.1.0' } }

            Mock Get-LatestChangelogVersion { }

            { Assert-ChangelogVersion `
                -Psd1 'm.psd1' } |
                Should -Throw '*version section found*'
        }
    }

    Context 'when the manifest has no ModuleVersion' {

        It 'throws' {

            Mock Import-PowerShellDataFile {
                @{ } }

            Mock Get-LatestChangelogVersion {
                '8.1.0' }

            { Assert-ChangelogVersion `
                -Psd1 'm.psd1' } |
                Should -Throw '*no ModuleVersion*'
        }
    }
}
