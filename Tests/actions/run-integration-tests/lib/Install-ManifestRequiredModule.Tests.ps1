BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Install-ManifestRequiredModule.ps1"

    # Builds the slice of an installed module's info the version check reads.
    function New-InstalledModuleStub {
        param(
            [string] $Version
        )

        [PSCustomObject] @{
            Version = [version] $Version }
    }
}

Describe 'Install-ManifestRequiredModule' {

    BeforeEach {

        # Install-Module first: Pester finds a command's module through Get-Module,
        # which a mock that answers nothing would hide.
        Mock Install-Module {}
        Mock Get-Module {}
        Mock Start-Sleep {}
        Mock Write-Host {}
        Mock Write-Warning {}
    }

    Context 'the requirement is a bare name' {

        It 'installs the module, for the current user, when no copy is installed' {

            Install-ManifestRequiredModule -Requirement 'Some.Module'

            Should -Invoke Install-Module `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Name -eq 'Some.Module' `
                        -and $Scope -eq 'CurrentUser' `
                        -and -not $RequiredVersion `
                        -and -not $MinimumVersion `
                        -and -not $MaximumVersion
                }
        }

        It 'installs nothing when any copy is installed' {

            Mock Get-Module {
                New-InstalledModuleStub -Version '0.1' }

            Install-ManifestRequiredModule -Requirement 'Some.Module'

            Should -Invoke Install-Module `
                -Times 0 `
                -Exactly
        }

        It 'looks among every installed copy, not only the loaded one' {

            Install-ManifestRequiredModule -Requirement 'Some.Module'

            Should -Invoke Get-Module `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $ListAvailable `
                        -and $Name -eq 'Some.Module'
                }
        }
    }

    Context 'the requirement names a minimum version' {

        BeforeEach {

            $Script:Requirement = @{
                ModuleName = 'Some.Module'
                ModuleVersion = '2.0' }
        }

        It 'installs at least that version when only an older copy is installed' {

            Mock Get-Module {
                New-InstalledModuleStub -Version '1.5' }

            Install-ManifestRequiredModule -Requirement $Script:Requirement

            Should -Invoke Install-Module `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Name -eq 'Some.Module' `
                        -and $MinimumVersion -eq '2.0'
                }
        }

        It 'installs nothing when a newer copy is installed' {

            Mock Get-Module {
                New-InstalledModuleStub -Version '2.1' }

            Install-ManifestRequiredModule -Requirement $Script:Requirement

            Should -Invoke Install-Module `
                -Times 0 `
                -Exactly
        }
    }

    Context 'the requirement names an exact version' {

        It 'installs exactly that version when only another copy is installed' {

            Mock Get-Module {
                New-InstalledModuleStub -Version '1.2.4' }

            Install-ManifestRequiredModule -Requirement @{
                ModuleName = 'Some.Module'
                RequiredVersion = '1.2.3' }

            Should -Invoke Install-Module `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $RequiredVersion -eq '1.2.3'
                }
        }
    }

    Context 'the requirement names a maximum version' {

        It 'installs at most that version when only a newer copy is installed' {

            Mock Get-Module {
                New-InstalledModuleStub -Version '3.1' }

            Install-ManifestRequiredModule -Requirement @{
                ModuleName = 'Some.Module'
                MaximumVersion = '3.0' }

            Should -Invoke Install-Module `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $MaximumVersion -eq '3.0'
                }
        }
    }

    Context 'the install fails, then succeeds' {

        BeforeEach {

            $Script:InstallCalls = 0

            Mock Install-Module {

                $Script:InstallCalls++

                if ($Script:InstallCalls -lt 3) {
                    throw 'Unable to resolve package source'
                }
            }

            Install-ManifestRequiredModule -Requirement 'Some.Module'
        }

        It 'tries again until it succeeds' {

            Should -Invoke Install-Module `
                -Times 3 `
                -Exactly
        }

        It 'waits longer before each new try' {

            Should -Invoke Start-Sleep `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Seconds -eq 5
                }

            Should -Invoke Start-Sleep `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $Seconds -eq 10
                }
        }

        It 'warns at each failed try, with the reason' {

            Should -Invoke Write-Warning `
                -Times 2 `
                -Exactly `
                -ParameterFilter {
                    $Message -like '*Some.Module*Unable to resolve package source*'
                }
        }
    }

    Context 'the install fails every time' {

        BeforeEach {

            Mock Install-Module {
                throw 'Unable to resolve package source' }
        }

        It 'throws, naming the module and the reason' {

            { Install-ManifestRequiredModule `
                -Requirement 'Some.Module' } |
                Should -Throw '*Some.Module*Unable to resolve package source*'
        }

        It 'gives up after three tries' {

            { Install-ManifestRequiredModule `
                -Requirement 'Some.Module' } |
                Should -Throw

            Should -Invoke Install-Module `
                -Times 3 `
                -Exactly
        }
    }
}
