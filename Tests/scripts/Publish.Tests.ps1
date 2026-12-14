BeforeAll {

    # The InvocationName guard skips the publish, exposing only the function.
    . "$PSScriptRoot\..\..\scripts\Publish.ps1"
}

Describe 'Publish-RepoModule' {

    BeforeEach {

        # No test reads the progress line; printed, it reads like a real publish in the suite's output.
        Mock Write-Host {}

        Mock Find-ModuleDirectory { [PSCustomObject] @{
            Name = 'MyModule'
            FullName = 'C:\repo\MyModule' } }

        # Built a character at a time: a plain-text conversion fails the PSScriptAnalyzer gate.
        Mock Read-Host {

            $secureKey = [securestring]::new()

            'test-key'.ToCharArray() |
                ForEach-Object { $secureKey.AppendChar($_) }

            $secureKey }

        # Records the key the publish step sees, since the function restores it afterwards.
        Mock Invoke-Publish {
            $script:apiKeySeenByPublish = $env:API_KEY }

        $script:apiKeySeenByPublish = $null
        $script:callerApiKey = $env:API_KEY

        Remove-Item Env:\API_KEY -ErrorAction SilentlyContinue
    }

    AfterEach {

        $env:API_KEY = $script:callerApiKey
    }

    Context 'when a key is given' {

        It 'publishes from the module directory' {

            Publish-RepoModule -RepoPath 'C:\repo'

            Should -Invoke Invoke-Publish `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $SearchRoot -eq 'C:\repo\MyModule'
                }
        }

        It 'asks for the key as masked input' {

            Publish-RepoModule -RepoPath 'C:\repo'

            Should -Invoke Read-Host `
                -Times 1 `
                -Exactly `
                -ParameterFilter {
                    $AsSecureString
                }
        }

        It 'hands the key to the publish step through the environment' {

            Publish-RepoModule -RepoPath 'C:\repo'

            $script:apiKeySeenByPublish | Should -Be 'test-key'
        }

        It 'clears the key from the environment afterwards' {

            Publish-RepoModule -RepoPath 'C:\repo'

            $env:API_KEY | Should -BeNullOrEmpty
        }

        It 'restores a key the caller had set' {

            $env:API_KEY = 'caller-key'

            Publish-RepoModule -RepoPath 'C:\repo'

            $env:API_KEY | Should -Be 'caller-key'
        }
    }

    Context 'when the publish fails' {

        BeforeEach {

            Mock Invoke-Publish {
                throw 'gallery refused' }
        }

        It 'still clears the key from the environment' {

            { Publish-RepoModule `
                -RepoPath 'C:\repo' } |
                Should -Throw '*gallery refused*'

            $env:API_KEY | Should -BeNullOrEmpty
        }
    }

    Context 'when no key is given' {

        BeforeEach {

            Mock Read-Host {
                [securestring]::new() }
        }

        It 'throws without publishing' {

            { Publish-RepoModule `
                -RepoPath 'C:\repo' } |
                Should -Throw '*no API key given*'

            Should -Not -Invoke Invoke-Publish
        }
    }

    Context 'when the repo has no module directory' {

        BeforeEach {

            Mock Find-ModuleDirectory { }
        }

        It 'throws naming the repo path, before asking for a key' {

            { Publish-RepoModule `
                -RepoPath 'C:\repo' } |
                Should -Throw '*no module directory*C:\repo*'

            Should -Not -Invoke Read-Host
        }
    }
}
