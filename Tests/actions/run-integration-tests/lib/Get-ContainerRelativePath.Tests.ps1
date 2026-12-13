BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRunContract.ps1"
    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\Get-ContainerRelativePath.ps1"
}

Describe 'Get-ContainerRelativePath' {

    Context 'file nested under root' {

        It 'prefixes with /repo/ and normalises backslashes' {

            $root = 'C:\repo'
            $file = [System.IO.FileInfo]'C:\repo\Tests\Foo.Tests.ps1'

            $result = Get-ContainerRelativePath `
                -ResolvedRoot $root `
                -File $file

            $result | Should -Be '/repo/Tests/Foo.Tests.ps1'
        }
    }

    Context 'file directly under root' {

        It 'returns a single-level path' {

            $root = 'C:\repo'
            $file = [System.IO.FileInfo]'C:\repo\Foo.Tests.ps1'

            $result = Get-ContainerRelativePath `
                -ResolvedRoot $root `
                -File $file

            $result | Should -Be '/repo/Foo.Tests.ps1'
        }
    }

    Context 'deeply nested file' {

        It 'preserves all path segments' {

            $root = 'C:\repo'
            $file = [System.IO.FileInfo]'C:\repo\Tests\Integration.DockerHost\Sub\Foo.Tests.ps1'

            $result = Get-ContainerRelativePath `
                -ResolvedRoot $root `
                -File $file

            $result | Should -Be '/repo/Tests/Integration.DockerHost/Sub/Foo.Tests.ps1'
        }
    }
}
