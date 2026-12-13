BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\run-integration-tests\lib\ConvertTo-TestFileInfos.ps1"
}

Describe 'ConvertTo-TestFileInfos' {

    Context 'single path' {

        It 'returns one FileInfo with the correct name' {

            $result = ConvertTo-TestFileInfos -CsvPaths 'C:\repo\Tests\Foo.Tests.ps1'

            $result.Count | Should -Be 1
            $result[0].Name | Should -Be 'Foo.Tests.ps1'
        }
    }

    Context 'multiple paths' {

        It 'returns one FileInfo per entry' {

            $result = ConvertTo-TestFileInfos -CsvPaths 'C:\repo\A.Tests.ps1,C:\repo\B.Tests.ps1'

            $result.Count | Should -Be 2
        }

        It 'preserves the correct file names' {

            $result = ConvertTo-TestFileInfos -CsvPaths 'C:\repo\A.Tests.ps1,C:\repo\B.Tests.ps1'

            $result[0].Name | Should -Be 'A.Tests.ps1'
            $result[1].Name | Should -Be 'B.Tests.ps1'
        }
    }

    Context 'empty string' {

        It 'returns an empty array' {

            $result = ConvertTo-TestFileInfos -CsvPaths ''

            $result.Count | Should -Be 0
        }
    }

    Context 'consecutive commas produce empty entries' {

        It 'drops the empty entries' {

            $result = ConvertTo-TestFileInfos -CsvPaths 'C:\repo\A.Tests.ps1,,C:\repo\B.Tests.ps1'

            $result.Count | Should -Be 2
        }
    }
}
