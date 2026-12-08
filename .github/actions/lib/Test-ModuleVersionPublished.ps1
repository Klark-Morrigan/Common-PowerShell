# Returns whether this exact module version is already on PSGallery.
#
# PSGallery, not the git tag, is the source of truth for publication state,
# so the release gate, the publish step and the local version report all ask it here.
#
function Test-ModuleVersionPublished {
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Name,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Version
    )

    # Find-Module errors when the exact version (or the module) is absent;
    # SilentlyContinue turns that into "not published" without a try/catch.
    $published = Find-Module `
        -Name $Name `
        -RequiredVersion $Version `
        -Repository PSGallery `
        -ErrorAction SilentlyContinue

    return [bool] $published
}
