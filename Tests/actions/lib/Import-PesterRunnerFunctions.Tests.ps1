Describe 'Import-PesterRunnerFunctions' {

    BeforeAll {

        $Script:LibDir = (Resolve-Path "$PSScriptRoot\..\..\..\.github\actions\lib").Path

        # Dot-sourced inside a script block, so what it loads lands there and can be inspected,
        # away from this suite's own scope.
        $Script:LoadedNames = & {

            . ([IO.Path]::Combine($Script:LibDir, 'Import-PesterRunnerFunctions.ps1'))

            Get-ChildItem function: | ForEach-Object Name
        }
    }

    It 'loads every function of the pester folder into the caller''s scope' {

        $pesterFunctionNames = Get-ChildItem `
            -LiteralPath ([IO.Path]::Combine($Script:LibDir, 'pester')) `
            -Filter '*.ps1' |
            ForEach-Object BaseName

        $pesterFunctionNames |
            Where-Object { $_ -notin $Script:LoadedNames } |
            Should -BeNullOrEmpty
    }

    It 'loads the annotation functions the run function needs' {

        $Script:LoadedNames |
            Should -Contain 'Format-GitHubErrorAnnotation'

        $Script:LoadedNames |
            Should -Contain 'Write-AnnotationLimitNotice'
    }
}
