BeforeAll {

    . "$PSScriptRoot\..\..\scripts\Get-SshTestImageName.ps1"

    # Writes an action file with the given text and returns its path.
    function New-ActionFile {
        param(
            [string] $Text
        )

        $path = Join-Path $TestDrive "action-$([guid]::NewGuid()).yml"

        Set-Content `
            -LiteralPath $path `
            -Value $Text

        $path
    }
}

Describe 'Get-SshTestImageName' {

    Context 'the action declares the image name with a quoted default' {

        It 'returns the default' {

            $actionFile = New-ActionFile -Text @'
name: Build SSH test image
inputs:
  image-name:
    description: Local image tag to load into the Docker daemon.
    required: false
    default: 'infra-ssh-test-image'
runs:
  using: composite
'@

            Get-SshTestImageName `
                -ActionFile $actionFile |
                Should -Be 'infra-ssh-test-image'
        }
    }

    Context 'the default is not quoted' {

        It 'returns it all the same' {

            $actionFile = New-ActionFile -Text @'
inputs:
  image-name:
    default: other-image
'@

            Get-SshTestImageName `
                -ActionFile $actionFile |
                Should -Be 'other-image'
        }
    }

    Context 'another input comes first with a default of its own' {

        It 'returns the image name''s default, not the first default in the file' {

            $actionFile = New-ActionFile -Text @'
inputs:
  cache:
    default: 'gha'
  image-name:
    default: 'the-image'
'@

            Get-SshTestImageName `
                -ActionFile $actionFile |
                Should -Be 'the-image'
        }
    }

    Context 'the image name input has no default' {

        It 'throws, naming the file' {

            $actionFile = New-ActionFile -Text @'
inputs:
  image-name:
    required: true
  cache:
    default: 'gha'
'@

            { Get-SshTestImageName `
                -ActionFile $actionFile } |
                Should -Throw "*$actionFile*"
        }
    }

    Context 'the action file does not exist' {

        It 'throws, naming the file' {

            { Get-SshTestImageName `
                -ActionFile "$TestDrive\missing.yml" } |
                Should -Throw '*missing.yml*'
        }
    }
}
