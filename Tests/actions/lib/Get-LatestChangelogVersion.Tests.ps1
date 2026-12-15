BeforeAll {

    . "$PSScriptRoot\..\..\..\.github\actions\lib\Get-LatestChangelogVersion.ps1"
}

Describe 'Get-LatestChangelogVersion' {

    Context 'when the changelog has released versions' {

        BeforeEach {

            Mock Get-Content {
                '# Changelog',
                '',
                '## [Unreleased]',
                '',
                '## [8.1.0] - 2026-06-14',
                '### Added',
                '- A thing.',
                '',
                '## [8.0.0] - 2026-06-13' }
        }

        It 'returns the topmost version, skipping [Unreleased]' {

            Get-LatestChangelogVersion `
                -Changelog 'CHANGELOG.md' |
                Should -Be '8.1.0'
        }

        It 'reads the provided changelog path' {

            Get-LatestChangelogVersion `
                -Changelog 'sub\CHANGELOG.md' |
                Out-Null

            Should -Invoke Get-Content `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $LiteralPath -eq 'sub\CHANGELOG.md'
                }
        }
    }

    Context 'when the latest version carries a pre-release suffix' {

        It 'returns the full version' {

            Mock Get-Content {
                '## [Unreleased]',
                '## [2.0.0-rc.1] - 2026-06-14' }

            Get-LatestChangelogVersion `
                -Changelog 'CHANGELOG.md' |
                Should -Be '2.0.0-rc.1'
        }
    }

    Context 'when the changelog has no version section' {

        It 'returns nothing' {

            Mock Get-Content {
                '# Changelog',
                '',
                '## [Unreleased]' }

            Get-LatestChangelogVersion `
                -Changelog 'CHANGELOG.md' |
                Should -BeNullOrEmpty
        }
    }
}
