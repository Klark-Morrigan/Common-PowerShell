BeforeAll {

    # The InvocationName guard skips the report, exposing only the function.
    . "$PSScriptRoot\..\..\scripts\Get-ModuleVersionStatus.ps1"
}

Describe 'Get-ModuleVersionStatus' {

    BeforeEach {

        Mock Find-ModuleDirectory { [PSCustomObject] @{
            Name = 'MyModule'
            FullName = 'C:\repo\MyModule' } }

        Mock Import-PowerShellDataFile { @{
            ModuleVersion = '1.2.0'
            FunctionsToExport = @('Get-Thing', 'Set-Thing') } }

        Mock Get-LatestChangelogVersion {
            '1.2.0' }

        Mock Test-ModuleVersionPublished {
            $false }
    }

    Context 'when the bump is complete and the version is not published' {

        It 'reports ready to release' {

            $status = Get-ModuleVersionStatus -RepoPath 'C:\repo'

            $status.Module | Should -Be 'MyModule'
            $status.ManifestVersion | Should -Be '1.2.0'
            $status.ChangelogVersion | Should -Be '1.2.0'
            $status.VersionsMatch | Should -BeTrue
            $status.VersionIsNew | Should -BeTrue
            $status.ReadyToRelease | Should -BeTrue
        }

        It 'counts the manifest exports' {

            (Get-ModuleVersionStatus `
                -RepoPath 'C:\repo').
                ExportCount |
                Should -Be 2
        }

        It 'reads the manifest named after the module directory' {

            Get-ModuleVersionStatus `
                -RepoPath 'C:\repo' |
                Out-Null

            Should -Invoke Import-PowerShellDataFile `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Path -eq 'C:\repo\MyModule\MyModule.psd1'
                }
        }

        It 'reads CHANGELOG.md at the repo root' {

            Get-ModuleVersionStatus `
                -RepoPath 'C:\repo' |
                Out-Null

            Should -Invoke Get-LatestChangelogVersion `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Changelog -eq 'C:\repo\CHANGELOG.md'
                }
        }

        It 'asks the gallery about the module name and manifest version' {

            Get-ModuleVersionStatus `
                -RepoPath 'C:\repo' |
                Out-Null

            Should -Invoke Test-ModuleVersionPublished `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Name -eq 'MyModule' `
                        -and $Version -eq '1.2.0'
                }
        }
    }

    Context 'when the changelog has not been promoted to the manifest version' {

        BeforeEach {

            Mock Get-LatestChangelogVersion {
                '1.1.0' }
        }

        It 'reports the mismatch and not ready' {

            $status = Get-ModuleVersionStatus -RepoPath 'C:\repo'

            $status.ChangelogVersion | Should -Be '1.1.0'
            $status.VersionsMatch | Should -BeFalse
            $status.ReadyToRelease | Should -BeFalse
        }
    }

    Context 'when the changelog has no version section' {

        BeforeEach {

            Mock Get-LatestChangelogVersion { }
        }

        It 'reports the mismatch and not ready' {

            $status = Get-ModuleVersionStatus -RepoPath 'C:\repo'

            $status.VersionsMatch | Should -BeFalse
            $status.ReadyToRelease | Should -BeFalse
        }
    }

    Context 'when the manifest version is already on PSGallery' {

        BeforeEach {

            Mock Test-ModuleVersionPublished {
                $true }
        }

        It 'reports not new and not ready' {

            $status = Get-ModuleVersionStatus -RepoPath 'C:\repo'

            $status.VersionIsNew | Should -BeFalse
            $status.ReadyToRelease | Should -BeFalse
        }
    }

    Context 'when the repo has no module directory' {

        BeforeEach {

            Mock Find-ModuleDirectory { }
        }

        It 'throws naming the repo path' {

            { Get-ModuleVersionStatus `
                -RepoPath 'C:\repo' } |
                Should -Throw '*no module directory*C:\repo*'
        }
    }
}
