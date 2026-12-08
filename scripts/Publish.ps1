<#
.SYNOPSIS
    Publishes a module repo's module to the PowerShell Gallery from this machine.

.DESCRIPTION
    Local-only entry point for publishing.
    CI uses the reusable action in .github\actions\publish\ directly -
    do not call this from workflows.

    Run after bumping the module's ModuleVersion;
    scripts\Get-ModuleVersionStatus.ps1 says whether the bump is ready.

    The API key is asked for as masked input, never taken as an argument:
    an argument lands in shell history and process listings.
    It reaches Invoke-Publish through $env:API_KEY for the call only,
    and the variable is restored afterwards, even when the publish fails.

    Generate a key at:
        https://www.powershellgallery.com/account/apikeys

.PARAMETER RepoPath
    Root of the module repo.

    The module is the first direct subdirectory holding a .psd1 of the same name,
    as the CI actions find it.

    Defaults to this repo, so another module repo's Publish.ps1 can forward here with its own root.

.EXAMPLE
    .\Publish.ps1

.EXAMPLE
    .\Publish.ps1 -RepoPath C:\a_Code\Infrastructure-Secrets

.NOTES
    The executable body is guarded by an InvocationName check,
    so tests can dot-source the file for its function without publishing.
#>

param(
    [string] $RepoPath = (Split-Path -Parent $PSScriptRoot)
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$actionsRoot = [IO.Path]::Combine($PSScriptRoot, '..', '.github', 'actions')
. ([IO.Path]::Combine($actionsRoot, 'lib', 'Find-ModuleDirectory.ps1'))
. ([IO.Path]::Combine($actionsRoot, 'publish', 'Invoke-Publish.ps1'))

function Publish-RepoModule {
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $RepoPath
    )

    $moduleDirectory = Find-ModuleDirectory -RootPath $RepoPath
    if (-not $moduleDirectory) {
        throw "Publish-RepoModule: no module directory with a .psd1 of the same name under '$RepoPath'."
    }

    $secureApiKey = Read-Host `
        -Prompt "PSGallery API key for $($moduleDirectory.Name)" `
        -AsSecureString

    # Checked before converting: ConvertFrom-SecureString throws an unhelpful error on an empty key.
    if ($secureApiKey.Length -eq 0) {
        throw 'Publish-RepoModule: no API key given; nothing published.'
    }

    $apiKey = ConvertFrom-SecureString `
        -SecureString $secureApiKey `
        -AsPlainText

    Write-Host "Publishing $($moduleDirectory.Name) to PSGallery ..."

    # Invoke-Publish reads the key from the environment;
    # the caller's own value, or its absence, comes back afterwards.
    $previousApiKey = $env:API_KEY
    $env:API_KEY = $apiKey

    try {
        Invoke-Publish -SearchRoot $moduleDirectory.FullName
    }
    finally {
        $env:API_KEY = $previousApiKey
    }
}

if ($MyInvocation.InvocationName -ne '.') {

    Publish-RepoModule -RepoPath $RepoPath
}
