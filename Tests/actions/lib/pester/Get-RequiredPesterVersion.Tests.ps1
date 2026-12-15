BeforeAll {

    . "$PSScriptRoot\..\..\..\..\.github\actions\lib\pester\Get-RequiredPesterVersion.ps1"
}

Describe 'Get-RequiredPesterVersion' {

    It 'returns a version' {

        Get-RequiredPesterVersion |
            Should -BeOfType [version]
    }

    It 'pins all three parts, so no release can stand in for another' {

        $version = Get-RequiredPesterVersion

        $version.Build | Should -BeGreaterOrEqual 0
        $version.Revision | Should -Be -1
    }
}
