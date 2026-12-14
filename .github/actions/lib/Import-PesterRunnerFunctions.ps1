# Loads everything a test runner needs to run Pester through Invoke-PesterRun:
# every function under pester\, and the annotation functions they use.
#
#   Dot-source it, so the functions land in the caller's scope:
#       . <actions>\lib\Import-PesterRunnerFunctions.ps1
#
#   Every runner, on the host or in a container, loads them this one way,
#   so a function added under pester\ needs no line anywhere else.
#
. ([IO.Path]::Combine($PSScriptRoot, 'Format-GitHubErrorAnnotation.ps1'))
. ([IO.Path]::Combine($PSScriptRoot, 'Write-AnnotationLimitNotice.ps1'))

$pesterRunnerFunctionFiles = Get-ChildItem `
    -LiteralPath ([IO.Path]::Combine($PSScriptRoot, 'pester')) `
    -Filter '*.ps1'

foreach ($pesterRunnerFunctionFile in $pesterRunnerFunctionFiles) {
    . $pesterRunnerFunctionFile.FullName
}
